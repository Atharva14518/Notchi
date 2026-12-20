import AppKit
import Combine

enum ActionError: LocalizedError {
    case failed(String)
    var errorDescription: String? { switch self { case .failed(let message): return message } }
}
struct ActionOptionsRequest: Identifiable {
    let id = UUID()
    let action: NativeFileAction
    let item: ShelfItem
}
struct MediaOptionsRequest: Identifiable {
    let id = UUID()
    let item: ShelfItem
}
struct ActionJob {
    enum Phase { case running, success, failure, cancelled }
    let itemID: UUID
    var phase: Phase = .running
    var fraction: Double?
    var estimatedRemaining: TimeInterval?
    var message: String = String(localized: "getting ready…")
    var result: ActionResult?
    var error: String?
}

@MainActor
final class ActionCoordinator: ObservableObject {
    @Published private(set) var ownBusy = false
    @Published private var background: [UUID: ActionCoordinator] = [:]
    private var backgroundSubscriptions: [UUID: AnyCancellable] = [:]
    var isBusy: Bool { ownBusy || background.values.contains(where: \.isBusy) }
    func coordinator(for id: UUID?) -> ActionCoordinator {
        guard let id, job?.itemID != id else { return self }
        return background[id] ?? self
    }
    private func child(for item: ShelfItem) -> ActionCoordinator {
        if background.count >= Limits.completedJobHistory {
            for (id, child) in background where !child.isBusy {
                background.removeValue(forKey: id); backgroundSubscriptions.removeValue(forKey: id)
                if background.count < Limits.completedJobHistory { break }
            }
        }
        let child = ActionCoordinator(settings: settings)
        background[item.id] = child
        backgroundSubscriptions[item.id] = child.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        return child
    }
    @Published private(set) var job: ActionJob?
    @Published var options: ActionOptionsRequest?
    @Published var mediaOptions: MediaOptionsRequest?
    @Published var errorMessage: String?
    @Published private(set) var lowerResolutionAction: NativeFileAction?
    @Published private(set) var successToken = 0
    @Published private(set) var errorToken = 0
    @Published private(set) var heavyPrompt: PreflightReport?
    @Published private(set) var preflightBlock: PreflightReport?
    private var approvalContinuation: CheckedContinuation<Bool, Never>?
    var scanHandler: ((ShelfItem, ScanMode) -> Void)?
    private let settings: SettingsStore?
    init(settings: SettingsStore? = nil) { self.settings = settings }
    private var lastAction: NativeFileAction?
    private var lastItem: ShelfItem?
    private var workTask: Task<Void, Never>?
    private var consumerTask: Task<Void, Never>?
    private var engineTask: Task<ActionResult, Error>?
    private var generation = UUID()
    private weak var boundStore: ShelfStore?
    private var shelfSubscription: AnyCancellable?
    private var importSubscription: AnyCancellable?
    private func observeShelf(_ store: ShelfStore) {
        guard boundStore !== store else { return }
        boundStore = store
        importSubscription = store.$isImporting.sink { [weak self] importing in
            guard importing, let self, !self.isBusy else { return }
            self.dismissResult()
        }
        shelfSubscription = store.$files.sink { [weak self] files in
            guard let self, !self.isBusy, let job = self.job, job.phase != .running else { return }
            let resultURLs = Set(job.result?.outputs ?? [])
            guard !files.contains(where: { $0.id == job.itemID || resultURLs.contains($0.url) }) else { return }
            self.job = nil; self.lowerResolutionAction = nil; self.errorMessage = nil
            self.lastAction = nil; self.lastItem = nil
        }
    }

    var isComplete: Bool { job?.phase == .success }
    var progress: Double { job?.fraction ?? 0.18 }
    var isIndeterminate: Bool { isBusy && job?.fraction == nil }
    var isMediaWorking: Bool { isBusy && (lastAction?.isMedia == true || (lastAction?.isCompression == true && (lastItem?.kind == .video || lastItem?.kind == .audio))) }
    var status: String { job?.message ?? "" }
    var isWaiting: Bool { heavyPrompt != nil || job?.message == String(localized: "Waiting") }
    func startHeavy() { heavyPrompt = nil; let pending = approvalContinuation; approvalContinuation = nil; pending?.resume(returning: true) }
    private func confirmHeavy(_ report: PreflightReport) async throws {
        try Task.checkCancellation()
        let accepted = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in heavyPrompt = report; approvalContinuation = continuation }
        } onCancel: { Task { @MainActor [weak self] in self?.rejectHeavy() } }
        guard accepted else { throw CancellationError() }
    }
    private func rejectHeavy() {
        heavyPrompt = nil; let pending = approvalContinuation; approvalContinuation = nil; pending?.resume(returning: false)
    }
    var isPresentingDialog: Bool { options != nil || mediaOptions != nil }
    var outputURL: URL? { job?.result?.outputs.first }
    func job(for id: UUID) -> ActionJob? { job?.itemID == id ? job : background[id]?.job(for: id) }
    var needsICloudDownload: Bool {
        guard job?.phase == .failure, let item = lastItem else { return false }
        return FileAvailability.needsDownload(item.url) && FileAvailability.isICloud(item.url)
    }
    func downloadAndRetry(store: ShelfStore) {
        guard let lastAction, let lastItem else { return }
        run(lastAction, item: lastItem, store: store, downloadFirst: true)
    }

    func request(_ action: NativeFileAction, item: ShelfItem, store: ShelfStore) {
        guard job(for: item.id)?.phase != .running else { return }
        switch action.operation {
        case .recognizeText: scanHandler?(item, .text)
        case .detectBarcodes: scanHandler?(item, .barcodes)
        case .convert, .compressImage, .compressPDF, .compressFile, .resize: options = ActionOptionsRequest(action: action, item: item)
        case .media(.trim(nil)): mediaOptions = MediaOptionsRequest(item: item)
        default: run(action, item: item, store: store)
        }
    }
    func confirmTrim(_ range: MediaRange, item: ShelfItem, store: ShelfStore) {
        mediaOptions = nil
        run(NativeFileAction(operation: .media(.trim(range))), item: item, store: store)
    }
    func confirm(format: ImageFormat, quality: QualityPreset, resize: ResizeSpec, allowConversion: Bool = false, store: ShelfStore) {
        guard let request = options else { return }
        var operation = request.action.operation
        switch operation {
        case .convert: operation = .convert(format)
        case .compressImage: operation = allowConversion ? .compressFile(quality, allowConversion: true) : .compressImage(quality)
        case .compressPDF: operation = .compressPDF(quality)
        case .compressFile: operation = .compressFile(quality, allowConversion: allowConversion)
        case .resize: operation = .resize(resize)
        default: break
        }
        options = nil
        run(NativeFileAction(operation: operation), item: request.item, store: store)
    }
    func dismissResult() {
        guard !isBusy else { return }
        job = nil; errorMessage = nil; lowerResolutionAction = nil; preflightBlock = nil
    }
    func retry(store: ShelfStore) {
        guard let lastAction, let lastItem else { return }
        run(lastAction, item: lastItem, store: store)
    }
    func tryLowerResolution(store: ShelfStore) {
        guard let lowerResolutionAction, let lastItem else { return }
        run(lowerResolutionAction, item: lastItem, store: store)
    }
    func cancelAll() { background.values.forEach { $0.cancelAll() }; cancel() }
    func cancel() {
        guard ownBusy else { return }
        rejectHeavy()
        // Invalidate callbacks before cancelling. An old process can finish
        // teardown after the next action starts without touching its UI state.
        generation = UUID()
        workTask?.cancel(); engineTask?.cancel(); consumerTask?.cancel()
        workTask = nil; engineTask = nil; consumerTask = nil
        ownBusy = false
        job?.phase = .cancelled; job?.fraction = nil; job?.estimatedRemaining = nil
        job?.message = String(localized: "cancelled · originals kept.")
    }
    func run(_ action: NativeFileAction, item: ShelfItem, store: ShelfStore, downloadFirst: Bool = false) {
        guard job(for: item.id)?.phase != .running else { return }
        if ownBusy { child(for: item).run(action, item: item, store: store, downloadFirst: downloadFirst); return }
        background.removeValue(forKey: item.id); backgroundSubscriptions.removeValue(forKey: item.id)
        // Reserve and publish synchronously so a same-event cancel/tap cannot
        // miss the job before the asynchronous engine starts.
        let token = begin(action, item: item, store: store, expandPanel: true)
        workTask = Task { [weak self] in
            guard let self else { return }
            _ = try? await executeStarted(action, item: item, store: store, token: token, expandPanel: true, downloadFirst: downloadFirst)
        }
    }
    private func begin(_ action: NativeFileAction, item: ShelfItem, store: ShelfStore, expandPanel: Bool) -> UUID {
        observeShelf(store)
        generation = UUID()
        ownBusy = true; errorMessage = nil; lowerResolutionAction = nil; preflightBlock = nil
        lastAction = action; lastItem = item
        Diagnostics.shared.record(.actionStarted)
        job = ActionJob(itemID: item.id)
        if expandPanel { store.isExpanded = true }
        return generation
    }

    /// One execution path for card taps and App Intents. Background callers await
    /// the actual result; they never need a window, options sheet or main-thread worker.
    @discardableResult
    func execute(_ action: NativeFileAction, item: ShelfItem, store: ShelfStore,
                 expandPanel: Bool = false, progress: (@MainActor (ActionProgress) -> Void)? = nil) async throws -> ActionResult {
        try Task.checkCancellation()
        guard job(for: item.id)?.phase != .running else { throw ActionError.failed(String(localized: "This file is already running")) }
        if ownBusy { return try await child(for: item).execute(action, item: item, store: store, expandPanel: expandPanel, progress: progress) }
        background.removeValue(forKey: item.id); backgroundSubscriptions.removeValue(forKey: item.id)
        let token = begin(action, item: item, store: store, expandPanel: expandPanel)
        return try await executeStarted(action, item: item, store: store, token: token, expandPanel: expandPanel, progress: progress)
    }
    private func executeStarted(_ action: NativeFileAction, item: ShelfItem, store: ShelfStore, token: UUID,
                                expandPanel: Bool, progress: (@MainActor (ActionProgress) -> Void)? = nil, downloadFirst: Bool = false) async throws -> ActionResult {
        guard generation == token else { throw CancellationError() }
        if Task.isCancelled {
            ownBusy = false; job?.phase = .cancelled
            job?.message = String(localized: "cancelled · originals kept.")
            throw CancellationError()
        }
        let wasVisible = store.isExpanded
        let (stream, reporter) = AsyncStream<ActionProgress>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let consumer = Task { [weak self] in
            for await update in stream {
                guard !Task.isCancelled, let self, generation == token else { return }
                job?.fraction = update.fraction.map { min(action.isMedia ? 0.995 : 0.97, max(0, $0)) }
                job?.estimatedRemaining = update.estimatedRemaining
                job?.message = update.message
                progress?(update)
            }
        }
        consumerTask = consumer
        let policy = settings?.value.originals ?? .keep
        let start = ProcessInfo.processInfo.systemUptime
        let largeFiles = settings?.value.largeFiles
        let engine = Task {
            if downloadFirst { try await FileMaterializer.shared.download(item.url, progress: reporter) }
            let approval: HeavyApproval? = wasVisible ? HeavyApproval(confirm: { [weak self] report in
                guard let self else { throw CancellationError() }; try await self.confirmHeavy(report)
            }) : nil
            return try await ExecutionContext.$approval.withValue(approval) {
                try await ExecutionContext.$allowHeavy.withValue(largeFiles) {
                    try await action.run(item: item, progress: reporter)
                }
            }
        }
        engineTask = engine
        defer {
            reporter.finish()
            if generation == token { ownBusy = false; engineTask = nil; consumerTask = nil }
        }
        do {
            let result = try await withTaskCancellationHandler(operation: { try await engine.value }, onCancel: { engine.cancel() })
            reporter.finish(); await consumer.value
            do {
                try Task.checkCancellation()
                guard generation == token else { throw CancellationError() }
                let remaining = wasVisible ? Motion.minimumJobDuration - (ProcessInfo.processInfo.systemUptime - start) : 0
                if remaining > 0 { try await Task.sleep(for: .seconds(remaining)) }
            } catch {
                await MediaActionWorker.shared.discard(result.outputs)
                throw error
            }
            if !result.outputs.isEmpty { store.addActionResult(result, source: item, policy: policy, expand: expandPanel) }
            Diagnostics.shared.record(.actionSucceeded)
            job?.phase = .success; job?.fraction = 1; job?.estimatedRemaining = 0
            job?.message = result.message; job?.result = result
            successToken += 1
            if wasVisible { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
            if settings?.value.suggestRecentActions == true {
                Task { await ShortcutDonations.record(action) }
            }
            return result
        } catch {
            reporter.finish(); await consumer.value
            if generation == token {
                if error is CancellationError {
                    Diagnostics.shared.record(.actionCancelled)
                    job?.phase = .cancelled; job?.message = String(localized: "cancelled · originals kept.")
                } else {
                    preflightBlock = (error as? PreflightError)?.report
                    Diagnostics.shared.record(.actionFailed)
                    job?.phase = .failure; job?.error = OutputSafety.friendly(error)
                    job?.message = String(localized: "that one didn’t work."); errorMessage = OutputSafety.friendly(error)
                    if case MediaError.targetTooSmall(let preset, let lower) = error, !lower {
                        lowerResolutionAction = NativeFileAction(operation: .media(.preset(preset, lowerResolution: true)))
                    }
                    errorToken += 1
                }
            }
            throw error
        }
    }
}
