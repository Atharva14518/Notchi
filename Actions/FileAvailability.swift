import Foundation
import Darwin

enum FileAccessError: LocalizedError {
    case downloadNeeded(iCloud: Bool), unavailable, denied, downloadPending
    var errorDescription: String? {
        switch self {
        case .downloadNeeded(let cloud): return cloud ? String(localized: "Download from iCloud") : String(localized: "Download in Finder")
        case .unavailable: return String(localized: "File unavailable")
        case .denied: return String(localized: "File access denied")
        case .downloadPending: return String(localized: "iCloud download pending. Use Download Now in Finder.")
        }
    }
}

enum FileAvailability {
    static func isDataless(_ flags: UInt32) -> Bool { flags & UInt32(SF_DATALESS) != 0 }
    static func needsDownload(_ url: URL) -> Bool {
        var info = stat()
        let path = url.resolvingSymlinksInPath().path
        // File Provider placeholders can report readable=true, a full logical
        // size and a nil downloading status despite having no local contents.
        if lstat(path, &info) == 0 && isDataless(info.st_flags) { return true }
        return (try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]))?.ubiquitousItemDownloadingStatus == .notDownloaded
    }
    static func isICloud(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true
    }
    static func requireLocal(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { throw FileAccessError.unavailable }
        if needsDownload(url) { throw FileAccessError.downloadNeeded(iCloud: isICloud(url)) }
        guard FileManager.default.isReadableFile(atPath: url.path) else { throw FileAccessError.denied }
    }
}

actor FileMaterializer {
    static let shared = FileMaterializer()
    func download(_ url: URL, progress: ActionProgress.Reporter) async throws {
        try Task.checkCancellation()
        guard FileAvailability.needsDownload(url) else { try FileAvailability.requireLocal(url); return }
        guard FileAvailability.isICloud(url) else { throw FileAccessError.downloadNeeded(iCloud: false) }
        progress.yield(.init(fraction: nil, message: String(localized: "Downloading…")))
        try FileManager.default.startDownloadingUbiquitousItem(at: url)
        let deadline = ProcessInfo.processInfo.systemUptime + 60
        while FileAvailability.needsDownload(url) {
            try Task.checkCancellation()
            guard ProcessInfo.processInfo.systemUptime < deadline else { throw FileAccessError.downloadPending }
            try await Task.sleep(for: .milliseconds(250))
        }
        try FileAvailability.requireLocal(url)
    }
}
