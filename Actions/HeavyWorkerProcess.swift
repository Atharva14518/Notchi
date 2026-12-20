import Foundation
import Darwin

struct WorkerRequest: Codable { let action: NativeFileAction; let item: ShelfItem; let report: PreflightReport; let root: URL }
struct WorkerMessage: Codable {
    var progress: ActionProgress?; var result: ActionResult?; var error: String?; var footprint: UInt64?
}
enum MemoryFootprint {
    static func stopChildren(_ pid: pid_t, depth: Int = 0) {
        guard depth < Limits.processTreeDepth else { return }
        var children = [pid_t](repeating: 0, count: Limits.processChildren)
        let length = Int32(children.count * MemoryLayout<pid_t>.size)
        _ = proc_listchildpids(pid, &children, length)
        for child in children where child > 0 && child != pid {
            stopChildren(child, depth: depth + 1); kill(child, SIGKILL)
        }
    }
    static func process(_ pid: pid_t) -> UInt64 {
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) { p in
            proc_pid_rusage(pid, RUSAGE_INFO_V2, UnsafeMutableRawPointer(p).assumingMemoryBound(to: rusage_info_t?.self))
        }
        return result == 0 ? info.ri_phys_footprint : 0
    }
    static func total(_ pid: pid_t = getpid(), depth: Int = 0) -> UInt64 {
        guard depth < Limits.processTreeDepth else { return 0 }
        var children = [pid_t](repeating: 0, count: Limits.processChildren)
        let length = Int32(children.count * MemoryLayout<pid_t>.size)
        _ = proc_listchildpids(pid, &children, length)
        return process(pid) + children.filter { $0 > 0 && $0 != pid }.reduce(0) { $0 + total($1, depth: depth + 1) }
    }
    static func current() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let status = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return status == KERN_SUCCESS ? info.phys_footprint : 0
    }
}
final class WorkerTelemetry: @unchecked Sendable {
    static let shared = WorkerTelemetry()
    private let lock = NSLock(); private var peak: UInt64 = 0
    func record(_ bytes: UInt64) { lock.lock(); peak = max(peak, bytes); lock.unlock() }
    func reset() { lock.lock(); peak = 0; lock.unlock() }
    var maximum: UInt64 { lock.lock(); defer { lock.unlock() }; return peak }
}

/// Same signed executable, no window/NSApplication initialization. Isolating
/// blocking Apple encoders lets Cancel/timeout terminate the actual work.
enum HeavyWorkerMain {
    static func run() -> Never {
        setpgid(0, 0)
        signal(SIGPIPE, SIG_IGN)
        let request: WorkerRequest
        do { request = try JSONDecoder().decode(WorkerRequest.self, from: FileHandle.standardInput.readDataToEndOfFile()) }
        catch { exit(64) }
        let output = WorkerOutput()
        let started = ProcessInfo.processInfo.systemUptime
        let timeout = request.report.classification == .heavy ? Limits.heavyTimeout : Limits.smoothTimeout
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        timer.schedule(deadline: .now(), repeating: Limits.watchdogInterval)
        timer.setEventHandler {
            if getppid() == 1 || ProcessInfo.processInfo.systemUptime - started > timeout {
                MemoryFootprint.stopChildren(getpid()); exit(130)
            }
            let bytes = MemoryFootprint.total()
            output.send(WorkerMessage(footprint: bytes))
            if bytes > Limits.maxWorkerFootprint { output.send(.init(error: String(localized: "Memory budget reached"))); MemoryFootprint.stopChildren(getpid()); exit(72) }
        }
        timer.resume()
        signal(SIGTERM, SIG_IGN)
        let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .global(qos: .utility))
        let task = Task.detached(priority: .utility) {
            let (stream, reporter) = AsyncStream<ActionProgress>.makeStream(bufferingPolicy: .bufferingNewest(1))
            let consumer = Task { for await progress in stream { output.send(.init(progress: progress)) } }
            do {
                let result = try await ExecutionContext.$report.withValue(request.report) {
                    try await JobWorkspace.$root.withValue(request.root) {
                        try await NativeActionWorker().execute(request.action, item: request.item, progress: reporter)
                    }
                }
                reporter.finish(); await consumer.value
                output.send(.init(result: result, footprint: MemoryFootprint.current())); exit(0)
            } catch {
                reporter.finish(); await consumer.value
                output.send(.init(error: OutputSafety.friendly(error))); exit(error is CancellationError ? 130 : 1)
            }
        }
        termination.setEventHandler { task.cancel() }; termination.resume()
        return withExtendedLifetime((timer, termination)) { dispatchMain() }
    }
}
private final class WorkerOutput: @unchecked Sendable {
    private let lock = NSLock()
    func send(_ event: WorkerMessage) {
        guard var data = try? JSONEncoder().encode(event) else { return }
        data.append(10); lock.lock(); defer { lock.unlock() }
        try? FileHandle.standardOutput.write(contentsOf: data)
    }
}

enum HeavyWorkerProcess {
    static var executable: URL? {
        if Bundle.main.bundleIdentifier == "com.notchi.Notchi" { return Bundle.main.executableURL }
        // XCTest builds the application dependency; no production fallback path.
        let testApp = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("build/Build/Products/Debug/Notchi.app/Contents/MacOS/Notchi")
        return FileManager.default.isExecutableFile(atPath: testApp.path) ? testApp : nil
    }
    static func execute(_ action: NativeFileAction, item: ShelfItem, report: PreflightReport,
                        progress: ActionProgress.Reporter) async throws -> ActionResult {
        guard let executable else { throw ActionError.failed(String(localized: "Worker unavailable")) }
        let root = try JobWorkspace.create()
        defer { try? FileManager.default.removeItem(at: root) }
        let request = WorkerRequest(action: action, item: item, report: report, root: root)
        let bridge = WorkerBridge(executable: executable, input: try JSONEncoder().encode(request), progress: progress, timeout: report.classification == .heavy ? Limits.heavyTimeout : Limits.smoothTimeout)
        let result = try await withTaskCancellationHandler { try await bridge.run() } onCancel: { bridge.cancel() }
        try Task.checkCancellation()
        return try JobWorkspace.publish(result)
    }
}
private final class WorkerBridge: @unchecked Sendable {
    private let process = Process(), lock = NSLock()
    private let timeout: TimeInterval
    private let input: Data, progress: ActionProgress.Reporter
    private var stopped = false, started = false, timedOut = false
    private var lastProgress = ProcessInfo.processInfo.systemUptime
    init(executable: URL, input: Data, progress: ActionProgress.Reporter, timeout: TimeInterval) {
        process.executableURL = executable; process.arguments = ["--notchi-worker"]
        process.qualityOfService = .utility
        self.input = input; self.progress = progress; self.timeout = timeout
    }
    func cancel() {
        DispatchQueue.global(qos: .utility).async { [self] in
            lock.lock(); stopped = true
            if started && process.isRunning { kill(process.processIdentifier, SIGTERM) }
            lock.unlock()
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + Limits.cancelGrace) { [self] in
                lock.lock(); defer { lock.unlock() }
                if started && process.isRunning { MemoryFootprint.stopChildren(process.processIdentifier); kill(-process.processIdentifier, SIGKILL); kill(process.processIdentifier, SIGKILL) }
            }
        }
    }
    func run() async throws -> ActionResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async { [self] in
                do { continuation.resume(returning: try blocking()) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }
    private func blocking() throws -> ActionResult {
        let stdin = Pipe(), stdout = Pipe()
        process.standardInput = stdin; process.standardOutput = stdout; process.standardError = FileHandle.nullDevice
        lock.lock()
        if stopped { lock.unlock(); throw CancellationError() }
        do { try process.run(); started = true; lock.unlock() } catch { lock.unlock(); throw error }
        try stdin.fileHandleForWriting.write(contentsOf: input); try stdin.fileHandleForWriting.close()
        let start = ProcessInfo.processInfo.systemUptime
        let watchdog = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        watchdog.schedule(deadline: .now() + Limits.watchdogInterval, repeating: Limits.watchdogInterval)
        watchdog.setEventHandler { [self] in
            lock.lock(); let last = lastProgress; lock.unlock()
            let now = ProcessInfo.processInfo.systemUptime
            if now - last > Limits.stallWarning { progress.yield(.init(fraction: nil, message: String(localized: "Taking too long. Cancel?"))) }
            if now - start > timeout { lock.lock(); timedOut = true; lock.unlock(); cancel() }
        }
        watchdog.resume(); defer { watchdog.cancel() }
        var pending = Data(), result: ActionResult?, failure: String?
        while let data = try stdout.fileHandleForReading.read(upToCount: Limits.ioBlock), !data.isEmpty {
            pending.append(data)
            while let end = pending.firstIndex(of: 10) {
                let line = pending[..<end]; pending.removeSubrange(...end)
                guard let event = try? JSONDecoder().decode(WorkerMessage.self, from: line) else { continue }
                if let footprint = event.footprint { WorkerTelemetry.shared.record(footprint) }
                if let update = event.progress {
                    lock.lock(); lastProgress = ProcessInfo.processInfo.systemUptime; lock.unlock()
                    progress.yield(update)
                }
                result = event.result ?? result; failure = event.error ?? failure
            }
            if pending.count > Limits.hashBlock { pending.removeAll() }
        }
        process.waitUntilExit()
        lock.lock(); let cancelled = stopped, expired = timedOut; lock.unlock()
        if expired { throw ActionError.failed(String(localized: "Job timed out")) }
        if cancelled { throw CancellationError() }
        guard process.terminationStatus == 0, let result else { throw ActionError.failed(failure ?? String(localized: "Worker stopped safely")) }
        return result
    }
}
