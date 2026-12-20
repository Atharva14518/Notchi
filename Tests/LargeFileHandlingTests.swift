import XCTest
import Foundation

final class LargeFileHandlingTests: XCTestCase {
    func testAllSizeBoundariesAndFeatureCaps() {
        for kind in Limits.Kind.allCases {
            let limits = Limits.files[kind]!
            XCTAssertEqual(PreflightChecker.classify(kind: kind, bytes: limits.smoothMax).classification, .smooth)
            XCTAssertEqual(PreflightChecker.classify(kind: kind, bytes: limits.smoothMax + 1).classification, .heavy)
            XCTAssertEqual(PreflightChecker.classify(kind: kind, bytes: limits.heavyMax).classification, .heavy)
            XCTAssertEqual(PreflightChecker.classify(kind: kind, bytes: limits.heavyMax + 1).classification, .blocked)
        }
        XCTAssertEqual(PreflightChecker.classify(kind: .pdf, bytes: 1, pages: 1000).classification, .smooth)
        XCTAssertEqual(PreflightChecker.classify(kind: .pdf, bytes: 1, pages: 1001).classification, .heavy)
        XCTAssertEqual(PreflightChecker.classify(kind: .image, bytes: 1, pixels: 400_000_000).classification, .heavy)
        XCTAssertEqual(PreflightChecker.classify(kind: .image, bytes: 1, pixels: 400_000_001).classification, .blocked)
        XCTAssertEqual(PreflightChecker.classify(kind: .pdf, bytes: Limits.GB, allowHeavy: false).classification, .blocked)
    }
    func testDiskCheckRequiresTwoAndAHalfInputsPlusReserve() {
        let needed = Int64(250_000_000) + Limits.diskReserve
        let denied = PreflightChecker.classify(kind: .pdf, bytes: 100_000_000, available: needed - 1)
        XCTAssertEqual(denied.classification, .blocked)
        XCTAssertEqual(denied.reason, String(localized: "Not enough disk space"))
        XCTAssertNotNil(denied.detail)
        XCTAssertEqual(PreflightChecker.classify(kind: .pdf, bytes: 100_000_000, available: needed).classification, .smooth)
        XCTAssertEqual(PreflightChecker.classify(kind: .image, bytes: 1, lowMemory: true).classification, .smooth)
    }
    func testHeavyQueueLimitsTwoAndCancelsWaitingWork() async throws {
        let queue = HeavyJobQueue(), a = UUID(), b = UUID(), c = UUID()
        try await queue.acquire(a); try await queue.acquire(b)
        let waiting = Task { try await queue.acquire(c) }
        try await Task.sleep(for: .milliseconds(30))
        let active = await queue.runningCount, count = await queue.waitingCount
        XCTAssertEqual(active, 2); XCTAssertEqual(count, 1)
        waiting.cancel()
        do { try await waiting.value; XCTFail("Waiting task must cancel") } catch is CancellationError { }
        await queue.release(a); await queue.release(b)
        let final = await queue.runningCount; XCTAssertEqual(final, 0)
    }
    func testSmoothJobsDoNotWaitForHeavySlots() async throws {
        let a = UUID(), b = UUID()
        try await HeavyJobQueue.shared.acquire(a); try await HeavyJobQueue.shared.acquire(b)
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/screenshot.png")
        let (_, reporter) = AsyncStream<ActionProgress>.makeStream(bufferingPolicy: .bufferingNewest(1)); defer { reporter.finish() }
        let start = ProcessInfo.processInfo.systemUptime
        do {
            let result = try await NativeFileAction(operation: .convert(.jpeg)).run(item: ShelfItem(url: source), progress: reporter)
            XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - start, 10)
            XCTAssertFalse(result.outputs.isEmpty)
            if let url = result.outputs.first { try FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            await HeavyJobQueue.shared.release(a); await HeavyJobQueue.shared.release(b)
        } catch { await HeavyJobQueue.shared.release(a); await HeavyJobQueue.shared.release(b); throw error }
    }
    func testAbandonedCleanupKeepsActiveAndUnownedFiles() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for (name, owner) in [("abandoned", Int32.max), ("active", ProcessInfo.processInfo.processIdentifier)] {
            let folder = root.appendingPathComponent(name); try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(String(owner).utf8).write(to: folder.appendingPathComponent("owner.pid"))
        }
        JobWorkspace.cleanAbandoned(in: root)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("abandoned").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("active").path))
    }
    func testCancelWorkerCleansItsTemporaryDirectory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let input = root.appendingPathComponent("cancel.pdf")
        try await Task.detached { try LargeFileFixtures.pdf(at: input, megabytes: 20) }.value
        let before = Set((try? FileManager.default.contentsOfDirectory(atPath: JobWorkspace.workRoot.path)) ?? [])
        let (_, reporter) = AsyncStream<ActionProgress>.makeStream(bufferingPolicy: .bufferingNewest(1)); defer { reporter.finish() }
        let report = PreflightReport(kind: .pdf, bytes: 20_000_000, classification: .heavy)
        let task = Task { try await HeavyWorkerProcess.execute(NativeFileAction(operation: .recognizeText), item: ShelfItem(url: input), report: report, progress: reporter) }
        try await Task.sleep(for: .milliseconds(100)); let start = ProcessInfo.processInfo.systemUptime; task.cancel()
        do { _ = try await task.value; XCTFail("Must cancel") } catch is CancellationError { }
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - start, 2)
        let after = Set((try? FileManager.default.contentsOfDirectory(atPath: JobWorkspace.workRoot.path)) ?? [])
        XCTAssertEqual(before, after)
        XCTAssertTrue(FileManager.default.fileExists(atPath: input.path))
    }
    func testEstimatesUseMeasuredThroughput() async {
        let name = "test-\(UUID())"
        let missing = await ThroughputHistory.shared.estimate(action: name, kind: .pdf, bytes: 100_000_000); XCTAssertNil(missing)
        await ThroughputHistory.shared.record(action: name, kind: .pdf, bytes: 100_000_000, seconds: 2)
        let estimate = await ThroughputHistory.shared.estimate(action: name, kind: .pdf, bytes: 200_000_000)
        XCTAssertEqual(estimate, 4)
    }
    @MainActor
    func testHeavyPromptsAndConcurrentCardCancellation() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ShelfStore(persistence: MemoryShelfPersistence()); defer { store.shutdown() }
        for name in ["one.docx", "two.docx"] {
            let url = root.appendingPathComponent(name); FileManager.default.createFile(atPath: url.path, contents: nil)
            let file = try FileHandle(forWritingTo: url); try file.truncate(atOffset: 201_000_000); try file.close()
            store.add([url])
        }
        let actions = ActionCoordinator()
        let first = store.files[0], second = store.files[1]
        actions.run(NativeFileAction(operation: .compressFile(.balanced)), item: first, store: store)
        actions.run(NativeFileAction(operation: .compressFile(.balanced)), item: second, store: store)
        let deadline = Date().addingTimeInterval(5)
        while (actions.heavyPrompt == nil || actions.coordinator(for: second.id).heavyPrompt == nil) && Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertNotNil(actions.heavyPrompt); XCTAssertNotNil(actions.coordinator(for: second.id).heavyPrompt)
        XCTAssertTrue(actions.isBusy)
        actions.cancelAll()
        XCTAssertFalse(actions.isBusy)
        XCTAssertNil(actions.heavyPrompt); XCTAssertNil(actions.coordinator(for: second.id).heavyPrompt)
        XCTAssertEqual(actions.job(for: first.id)?.phase, .cancelled)
        XCTAssertEqual(actions.job(for: second.id)?.phase, .cancelled)
    }
    func testServiceCapsAndTargetSizePlanner() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let video = root.appendingPathComponent("clip.mp4")
        FileManager.default.createFile(atPath: video.path, contents: nil)
        let file = try FileHandle(forWritingTo: video); try file.truncate(atOffset: 2_100_000_000); try file.close()
        let issue = try XCTUnwrap(SendLimits.issue(items: [ShelfItem(url: video)], service: .whatsapp))
        XCTAssertTrue(issue.canShrink); XCTAssertEqual(issue.maximum, Limits.send[.whatsapp])
        let command = try MediaPlanner.command(operation: .fit(Limits.send[.email]!), info: MediaInfo(duration: 60, hasVideo: true, hasAudio: true, videoBitrate: 10_000_000))
        XCTAssertEqual(command.targetBytes, Limits.send[.email])
        XCTAssertTrue(command.arguments.contains("h264_videotoolbox"))
    }
    func testBatchPreflightMeasuresEveryInput() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let urls = [root.appendingPathComponent("one.tiff"), root.appendingPathComponent("two.tiff")]
        for url in urls {
            FileManager.default.createFile(atPath: url.path, contents: nil)
            let file = try FileHandle(forWritingTo: url); try file.truncate(atOffset: 150_000_000); try file.close()
        }
        let report = try await PreflightChecker().inspect(ShelfItem(url: urls[0]),
            action: NativeFileAction(operation: .scanPDF(urls, searchable: false)))
        XCTAssertEqual(report.bytes, 300_000_000)
        XCTAssertEqual(report.classification, .heavy)
        XCTAssertEqual(report.requiredDisk, 750_000_000)
    }
}
