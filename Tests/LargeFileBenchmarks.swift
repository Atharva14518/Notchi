import XCTest
import Foundation

private final class ResponsivenessProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var last = ProcessInfo.processInfo.systemUptime, gap: Double = 0, footprint: UInt64 = 0
    private let main = DispatchSource.makeTimerSource(queue: .main)
    private let memory = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
    init() {
        main.schedule(deadline: .now(), repeating: 1.0 / 60)
        main.setEventHandler { [weak self] in
            guard let self else { return }; let now = ProcessInfo.processInfo.systemUptime
            self.lock.lock(); self.gap = max(self.gap, now - self.last); self.last = now; self.lock.unlock()
        }
        memory.schedule(deadline: .now(), repeating: 0.02)
        memory.setEventHandler { [weak self] in
            guard let self else { return }; let bytes = MemoryFootprint.total()
            self.lock.lock(); self.footprint = max(self.footprint, bytes); self.lock.unlock()
        }
        main.resume(); memory.resume()
    }
    func stop() -> (memory: UInt64, gap: Double) {
        main.cancel(); memory.cancel(); lock.lock(); defer { lock.unlock() }; return (footprint, gap)
    }
}

final class LargeFileBenchmarks: XCTestCase {
    @MainActor
    func testGeneratedLargeCorpusMemoryResponsivenessAndIntegrity() async throws {
        let marker = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/run-large-file-benchmarks")
        guard ProcessInfo.processInfo.environment["NOTCHI_LARGE_BENCHMARKS"] == "1" || FileManager.default.fileExists(atPath: marker.path) else {
            throw XCTSkip("Run Scripts/benchmark_large_files.sh for generated large fixtures")
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("NotchiLargeBench-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var rows = ["type,input_bytes,seconds,peak_physical_bytes,max_main_gap_ms,output_bytes,state"]
        var failures: [String] = []
        for (kind, size) in [("pdf",50),("image",50),("pdf",200),("image",200),("pdf",800),("image",800),("video",1000)] {
            let source = root.appendingPathComponent("\(kind)-\(size).\(kind == "pdf" ? "pdf" : kind == "image" ? "tiff" : "avi")")
            try await Task.detached(priority: .utility) {
                if kind == "pdf" { try LargeFileFixtures.pdf(at: source, megabytes: size) }
                else if kind == "image" { try LargeFileFixtures.image(at: source, megabytes: size) }
                else { try LargeFileFixtures.video(at: source) }
            }.value
            let original = try await Task.detached { try CompressionPolicy.digest(source) }.value
            let before = try CompressionPolicy.bytes(source)
            let action = NativeFileAction(operation: .compressFile(.balanced))
            let plan = try await PreflightChecker().inspect(ShelfItem(url: source), action: action)
            XCTAssertEqual(plan.classification, size == 800 ? .heavy : .smooth)
            let (_, reporter) = AsyncStream<ActionProgress>.makeStream(bufferingPolicy: .bufferingNewest(1))
            let probe = ResponsivenessProbe(), start = ProcessInfo.processInfo.systemUptime
            var output: ActionResult?, state = "", error: Error?
            do { output = try await action.run(item: ShelfItem(url: source), progress: reporter); state = output?.message ?? "Done" }
            catch let failure { error = failure; state = failure.localizedDescription }
            let elapsed = ProcessInfo.processInfo.systemUptime - start
            // Allow the next main-queue tick to observe any terminal stall.
            try await Task.sleep(for: .milliseconds(20))
            let metrics = probe.stop(); reporter.finish()
            let after = output?.afterBytes ?? before
            let row = "\(kind),\(before),\(String(format: "%.3f", elapsed)),\(metrics.memory),\(String(format: "%.2f", metrics.gap * 1000)),\(after),\(state.replacingOccurrences(of: ",", with: ";"))"
            print("LARGE_BENCHMARK \(row)"); rows.append(row)
            if let error { failures.append("\(kind) \(size): \(error.localizedDescription)") }
            XCTAssertLessThan(metrics.gap, 0.1, "Main-thread gap for \(kind) \(size)")
            XCTAssertLessThan(metrics.memory, 1_000_000_000, "Physical memory for \(kind) \(size)")
            XCTAssertLessThanOrEqual(after, before)
            let unchanged = try await Task.detached { try CompressionPolicy.digest(source) }.value
            XCTAssertEqual(original, unchanged)
            if let output = output?.outputs.first { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }
            try FileManager.default.removeItem(at: source)
        }
        let destination = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/large-file-benchmark.csv")
        try (rows.joined(separator: "\n") + "\n").write(to: destination, atomically: true, encoding: .utf8)
        XCTAssertTrue(failures.isEmpty, failures.joined(separator: "\n"))
    }
}
