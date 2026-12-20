import Foundation

/// A preflight is advisory; writers must still propagate ENOSPC and permission
/// errors. Never delete user data to free space. Values are injectable in tests.
enum OutputSafety {
    static let reserveBytes: Int64 = Limits.diskReserve
    static func validate(available: Int64?, required: Int64) throws {
        if let available, available < max(0, required) + reserveBytes {
            throw ActionError.failed(String(localized: "Not enough disk space. Free some space and retry."))
        }
    }
    static func preflight(at directory: URL, expectedBytes: Int64 = 0) throws {
        let values = try directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        try validate(available: values.volumeAvailableCapacityForImportantUsage, required: expectedBytes)
        try Task.checkCancellation()
    }
    static func friendly(_ error: Error) -> String {
        let ns = error as NSError
        let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError
        if (ns.domain == NSCocoaErrorDomain && ns.code == NSFileWriteOutOfSpaceError)
            || (ns.domain == NSPOSIXErrorDomain && ns.code == 28)
            || (underlying?.domain == NSPOSIXErrorDomain && underlying?.code == 28) {
            return String(localized: "Not enough disk space. Free some space and retry.")
        }
        if (ns.domain == NSCocoaErrorDomain && [NSFileReadNoPermissionError, NSFileWriteNoPermissionError].contains(ns.code))
            || (ns.domain == NSPOSIXErrorDomain && [1, 13].contains(ns.code)) {
            return String(localized: "File access denied. Choose the file or folder again.")
        }
        return error.localizedDescription
    }
}
