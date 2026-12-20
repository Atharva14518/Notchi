import Foundation

/// Decimal bytes match Finder/service labels. Shelf references have no cap.
enum Limits {
    static let MB: Int64 = 1_000_000, GB: Int64 = 1_000_000_000
    enum Kind: String, CaseIterable, Codable, Sendable { case image, pdf, video, audio, office, other }
    struct Range: Sendable { let smoothMax: Int64; let heavyMax: Int64 }
    static let files: [Kind: Range] = [
        .image: .init(smoothMax: 200 * MB, heavyMax: GB),
        .pdf: .init(smoothMax: 500 * MB, heavyMax: 2 * GB),
        .video: .init(smoothMax: 4 * GB, heavyMax: 20 * GB),
        .audio: .init(smoothMax: GB, heavyMax: 4 * GB),
        .office: .init(smoothMax: 200 * MB, heavyMax: GB),
        .other: .init(smoothMax: 4 * GB, heavyMax: 20 * GB)
    ]
    static let imageMaxPixels: Int64 = 400_000_000
    static let imageTileThreshold: Int64 = 100_000_000
    static let imageBitmapMaxPixels: Int64 = 16_777_216
    static let imageWorkDimension = 4096
    static let imageTileRows = 256
    static let pdfSmoothPages = 1_000
    static let pdfStreamingBytes = 8 * MB
    static let pdfStreamingPages = 40
    static let pdfMaxRasterDimension = 4096
    static let diskMultiplier = 2.5
    static let diskReserve: Int64 = 64 * 1024 * 1024
    static let maxHeavyJobs = 2
    static let maxSmoothWorkers = 4
    static let maxWorkerFootprint: UInt64 = 768 * 1024 * 1024
    static let processChildren = 256
    static let processTreeDepth = 8
    static let completedJobHistory = 64
    static let stallWarning: TimeInterval = 20
    static let smoothTimeout: TimeInterval = 300
    static let heavyTimeout: TimeInterval = 1800
    static let watchdogInterval: TimeInterval = 0.5
    static let cancelGrace: TimeInterval = 0.4
    static let ioBlock = 64 * 1024
    static let hashBlock = 1024 * 1024
    static let archiveDirectoryBytes = 16 * 1024 * 1024
    static let archiveMaxEntries = 20_000
    static let archiveExpandedMax: Int64 = 4 * GB
    static let officeImageMax: Int64 = GB
    static let scanPreviewPages = 20
    static let scanWorkDimension = 2200
    static let ocrTextCharacters = 20_000_000
    static let timingSamples = 20
    enum Service: String, CaseIterable, Sendable { case whatsapp, email }
    static let send: [Service: Int64] = [.whatsapp: 2 * GB, .email: 25 * MB]
    static func kind(_ item: ShelfItem) -> Kind {
        if ["docx", "pptx", "xlsx"].contains(item.url.pathExtension.lowercased()) { return .office }
        switch item.kind { case .image: return .image; case .pdf: return .pdf; case .video: return .video; case .audio: return .audio; default: return .other }
    }
    static func label(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .decimal) }
}
