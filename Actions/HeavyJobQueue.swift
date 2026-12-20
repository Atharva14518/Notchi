import Foundation

actor HeavyJobQueue {
    static let shared = HeavyJobQueue()
    private struct Waiter { let id: UUID; let resume: CheckedContinuation<Void, Error> }
    private var active = Set<UUID>()
    private var waiting: [Waiter] = []
    private let capacity: Int
    init(capacity: Int = Limits.maxHeavyJobs) { self.capacity = capacity }
    var runningCount: Int { active.count }
    var waitingCount: Int { waiting.count }
    func acquire(_ id: UUID) async throws {
        try Task.checkCancellation()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if active.count < capacity { active.insert(id); continuation.resume() }
                else { waiting.append(Waiter(id: id, resume: continuation)) }
            }
        } onCancel: { Task { await self.cancel(id) } }
        do { try Task.checkCancellation() } catch { release(id); throw error }
    }
    private func cancel(_ id: UUID) {
        if let index = waiting.firstIndex(where: { $0.id == id }) { waiting.remove(at: index).resume.resume(throwing: CancellationError()) }
    }
    func release(_ id: UUID) {
        guard active.remove(id) != nil else { return }
        if !waiting.isEmpty { let next = waiting.removeFirst(); active.insert(next.id); next.resume.resume() }
    }
}
