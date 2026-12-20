import Foundation
import Darwin

enum JobWorkspace {
    @TaskLocal static var root: URL?
    static let smoothQueue = HeavyJobQueue(capacity: Limits.maxSmoothWorkers)
    static var workRoot: URL { FileManager.default.temporaryDirectory.appendingPathComponent("Notchi/Work", isDirectory: true) }
    static func resultFolder() -> URL {
        (root ?? FileManager.default.temporaryDirectory.appendingPathComponent("Notchi/Results")).appendingPathComponent(UUID().uuidString)
    }
    static func create() throws -> URL {
        let folder = workRoot.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(String(ProcessInfo.processInfo.processIdentifier).utf8).write(to: folder.appendingPathComponent("owner.pid"))
        return folder
    }
    static func publish(_ result: ActionResult) throws -> ActionResult {
        guard !result.outputs.isEmpty else { return result }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("Notchi/Results/\(UUID())")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        var copy = result; copy.outputs = []
        do {
            for output in result.outputs {
                try Task.checkCancellation()
                let target = destination.appendingPathComponent(output.lastPathComponent)
                try FileManager.default.moveItem(at: output, to: target); copy.outputs.append(target)
            }
            return copy
        } catch { try? FileManager.default.removeItem(at: destination); throw error }
    }
    static func cleanAbandoned(in root: URL = workRoot) {
        for folder in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isSymbolicLinkKey])) ?? [] {
            guard (try? folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true,
                  let text = try? String(contentsOf: folder.appendingPathComponent("owner.pid")),
                  let owner = Int32(text), owner > 0, kill(owner, 0) != 0, errno == ESRCH else { continue }
            try? FileManager.default.removeItem(at: folder)
        }
    }
}

struct HeavyApproval: Sendable { let confirm: @MainActor @Sendable (PreflightReport) async throws -> Void }
enum ExecutionContext {
    @TaskLocal static var allowHeavy: Bool?
    @TaskLocal static var report: PreflightReport?
    @TaskLocal static var approval: HeavyApproval?
}

enum ActionExecution {
    static func run(_ action: NativeFileAction, item: ShelfItem, progress: ActionProgress.Reporter) async throws -> ActionResult {
        let allowed: Bool
        if let override = ExecutionContext.allowHeavy { allowed = override }
        else { allowed = await MainActor.run { SettingsStore.shared.value.largeFiles } }
        let report = try await PreflightChecker().inspect(item, action: action, allowHeavy: allowed)
        if report.classification == .heavy, let approval = ExecutionContext.approval { try await approval.confirm(report) }
        let ticket = UUID(), heavy = report.classification == .heavy
        let isolated = !action.isReferenceOnly
        let queue = heavy ? HeavyJobQueue.shared : JobWorkspace.smoothQueue
        if isolated {
            progress.yield(.init(fraction: nil, message: String(localized: "Waiting")))
            try await queue.acquire(ticket)
        }
        let start = ProcessInfo.processInfo.systemUptime
        do {
            let result: ActionResult
            if isolated {
                result = try await HeavyWorkerProcess.execute(action, item: item, report: report, progress: progress)
            } else {
                result = try await ExecutionContext.$report.withValue(report) {
                    try await NativeActionWorker().execute(action, item: item, progress: progress)
                }
            }
            if isolated { await queue.release(ticket) }
            await ThroughputHistory.shared.record(action: action.id, kind: report.kind, bytes: report.bytes,
                                                 seconds: ProcessInfo.processInfo.systemUptime - start)
            return result
        } catch { if isolated { await queue.release(ticket) }; throw error }
    }
}
