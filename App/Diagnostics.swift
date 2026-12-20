import AppKit
import Sentry

/// A closed vocabulary prevents filenames, URLs, OCR text and error reasons
/// entering the local support log in the first place.
enum DiagnosticCode: String {
    case launched, terminated, permissionGranted, permissionUnavailable
    case actionStarted, actionSucceeded, actionCancelled, actionFailed
    case displayChanged, slept, woke
}
@MainActor
final class Diagnostics {
    static let shared = Diagnostics()
    private var entries: [String] = []
    func record(_ code: DiagnosticCode) {
        entries.append("\(ISO8601DateFormatter().string(from: .now)) \(code.rawValue)")
        if entries.count > 100 { entries.removeFirst(entries.count - 100) }
    }
    func supportReport(includeLog: Bool) -> String {
        var text = "Notchi \(AppConfig.releaseVersion) (\(AppConfig.buildNumber))\n"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        text += "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)\n"
        if includeLog { text += "\nRedacted session log (no files or paths):\n" + entries.joined(separator: "\n") }
        return text
    }
    var crashConfigured: Bool {
        guard let dsn = Bundle.main.object(forInfoDictionaryKey: "NotchiSentryDSN") as? String,
              let url = URL(string: dsn) else { return false }
        return url.scheme == "https" && url.host != nil
    }
    func configureCrashReporting() {
        // close disables capture and transmission when consent is revoked.
        SentrySDK.close()
        guard UserDefaults.standard.bool(forKey: "notchi.crashReporting"), crashConfigured,
              let dsn = Bundle.main.object(forInfoDictionaryKey: "NotchiSentryDSN") as? String else { return }
        SentrySDK.start { options in
            options.dsn = dsn
            options.sendDefaultPii = false
            options.enableAutoSessionTracking = false
            options.enableAutoPerformanceTracing = false
            options.enableAppHangTracking = false
            options.enableWatchdogTerminationTracking = false
            options.enableSwizzling = false
            options.enableNetworkTracking = false
            options.enableNetworkBreadcrumbs = false
            options.enableAutoBreadcrumbTracking = false
            options.enableCaptureFailedRequests = false
            options.enableFileIOTracing = false
            options.enableMetricKit = false
            options.maxBreadcrumbs = 0
            options.beforeBreadcrumb = { _ in nil }
            options.beforeSend = { event in
                guard UserDefaults.standard.bool(forKey: "notchi.crashReporting") else { return nil }
                return CrashPrivacy.sanitized(event)
            }
        }
    }
}

/// Rebuild from an allowlist, rather than attempting to regex arbitrary crash
/// dictionaries. Keep only addresses/UUIDs for dSYM symbolication. No exception
/// reasons, source filenames, binary paths, thread names, registers or context.
enum CrashPrivacy {
    static func sanitized(_ original: Event) -> Event {
        let safe = Event(level: original.level)
        safe.eventId = original.eventId
        safe.timestamp = original.timestamp
        safe.platform = "cocoa"
        safe.releaseName = "com.notchi.Notchi@" + AppConfig.releaseVersion
        safe.environment = "release"
        safe.threads = original.threads?.map { thread in
            let copy = SentryThread(threadId: thread.threadId)
            copy.crashed = thread.crashed; copy.current = thread.current; copy.isMain = thread.isMain
            copy.stacktrace = stack(thread.stacktrace)
            return copy
        }
        safe.exceptions = original.exceptions?.map { exception in
            let copy = Exception(value: "Details withheld", type: "NativeCrash")
            copy.threadId = exception.threadId
            copy.stacktrace = stack(exception.stacktrace)
            return copy
        }
        safe.stacktrace = stack(original.stacktrace)
        safe.debugMeta = original.debugMeta?.map { image in
            let copy = DebugMeta()
            copy.type = "macho"; copy.debugID = image.debugID.flatMap { UUID(uuidString: $0)?.uuidString }
            copy.imageSize = image.imageSize; copy.imageAddress = hex(image.imageAddress)
            copy.imageVmAddress = hex(image.imageVmAddress)
            copy.codeFile = "redacted-binary"
            return copy
        }
        return safe
    }
    private static func hex(_ value: String?) -> String? {
        guard let value, value.range(of: "^0x[0-9a-fA-F]+$", options: .regularExpression) != nil else { return nil }
        return value
    }
    private static func stack(_ original: SentryStacktrace?) -> SentryStacktrace? {
        guard let original else { return nil }
        return SentryStacktrace(frames: original.frames.map { frame in
            let copy = Frame()
            copy.instructionAddress = hex(frame.instructionAddress)
            copy.imageAddress = hex(frame.imageAddress)
            copy.symbolAddress = hex(frame.symbolAddress)
            copy.inApp = frame.inApp
            return copy
        }, registers: [:])
    }
}
