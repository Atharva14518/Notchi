import XCTest
import Sentry

final class ReleaseReadinessTests: XCTestCase {
    func testReleaseLabelUsesPrereleaseMetadataWithNumericBundleFallback() {
        XCTAssertEqual(AppConfig.releaseVersion(in: ["NotchiReleaseVersion": "1.0.0-rc1", "CFBundleShortVersionString": "1.0.0"]), "1.0.0-rc1")
        XCTAssertEqual(AppConfig.releaseVersion(in: ["CFBundleShortVersionString": "1.0.0"]), "1.0.0")
    }
    func testSilhouetteOnlyPublishesChangedPresentationMetrics() {
        final class Counter: @unchecked Sendable {
            private let lock = NSLock()
            private var stored = 0
            func increment() { lock.withLock { stored += 1 } }
            var value: Int { lock.withLock { stored } }
        }
        let counter = Counter()
        let initial = SilhouetteMetrics(size: CGSize(width: 170, height: 30), topRadius: 15, bottomRadius: 15)
        var shape = NotchSilhouette(metrics: initial, onPresentation: { _ in counter.increment() })
        shape.animatableData = shape.animatableData
        XCTAssertEqual(counter.value, 0)
        var next = shape.animatableData; next.first.first = 420
        shape.animatableData = next
        XCTAssertEqual(counter.value, 1)
        shape.animatableData = next
        XCTAssertEqual(counter.value, 1)
        XCTAssertEqual(shape.metrics.size.width, 420)
    }
    func testLowSpaceAndUnknownCapacity() throws {
        XCTAssertThrowsError(try OutputSafety.validate(available: OutputSafety.reserveBytes + 999, required: 1_000))
        XCTAssertNoThrow(try OutputSafety.validate(available: OutputSafety.reserveBytes + 1_000, required: 1_000))
        XCTAssertNoThrow(try OutputSafety.validate(available: nil, required: 1_000))
    }
    func testFriendlyDiskAndPermissionErrors() {
        XCTAssertTrue(OutputSafety.friendly(NSError(domain: NSPOSIXErrorDomain, code: 28)).contains("disk space"))
        XCTAssertTrue(OutputSafety.friendly(NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError)).contains("access denied"))
    }
    func testCrashPayloadDropsAllFileAndUserText() throws {
        let original = Event(level: .fatal)
        original.extra = ["file": "/Users/private/secret.pdf", "ocr": "private document text"]
        original.tags = ["name": "secret.pdf"]
        original.context = ["private": ["path": "/Users/private/secret.pdf"]]
        original.transaction = "secret.pdf"
        let frame = Frame()
        frame.fileName = "secret.pdf"; frame.package = "/Users/private/test"
        frame.function = "private function text"; frame.instructionAddress = "0x1234"
        frame.vars = ["private": "text"]
        let stack = SentryStacktrace(frames: [frame], registers: ["x0": "private"])
        let exception = Exception(value: "Failed to open secret.pdf", type: "PrivateException")
        exception.stacktrace = stack; original.exceptions = [exception]
        let image = DebugMeta(); image.codeFile = "/Users/private/Notchi.app/Contents/MacOS/Notchi"
        image.debugID = UUID().uuidString; image.imageAddress = "0x1000"; original.debugMeta = [image]
        let safe = CrashPrivacy.sanitized(original)
        let payload = try JSONSerialization.data(withJSONObject: safe.serialize(), options: [.sortedKeys])
        let text = String(decoding: payload, as: UTF8.self)
        for forbidden in ["/Users", "secret.pdf", "private", "PrivateException"] { XCTAssertFalse(text.contains(forbidden), forbidden) }
        XCTAssertTrue(text.contains("0x1234"))
        XCTAssertNotNil(safe.debugMeta?.first?.debugID)
    }
    @MainActor
    func testSupportReportOnlyIncludesLogWhenRequested() {
        let diagnostics = Diagnostics()
        diagnostics.record(.actionFailed)
        let clean = diagnostics.supportReport(includeLog: false)
        XCTAssertTrue(clean.contains("macOS"))
        XCTAssertFalse(clean.contains("actionFailed"))
        XCTAssertTrue(diagnostics.supportReport(includeLog: true).contains("actionFailed"))
        XCTAssertFalse(diagnostics.supportReport(includeLog: true).contains(NSHomeDirectory()))
    }
}
