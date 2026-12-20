import SwiftUI

struct ShelfView: View {
    @ObservedObject var store: ShelfStore
    @ObservedObject var actions: ActionCoordinator
    @ObservedObject var sharing: ShareAction
    @ObservedObject var links: LinkCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var currentActions: ActionCoordinator { actions.coordinator(for: (store.activeItem ?? store.files.last)?.id) }
    private var shownJob: ActionJob? {
        guard let item = store.activeItem ?? store.files.last else { return actions.job }
        return actions.job(for: item.id) ?? (actions.job?.result?.outputs.contains(item.url) == true ? actions.job : nil)
    }
    @State private var allFiles = false
    var body: some View {
        VStack(alignment: .leading, spacing: PanelLayout.shelfGap) {
            if !store.files.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(store.files.suffix(4).enumerated()), id: \.element.id) { index, item in
                            FileCard(file: item, index: index, store: store, actions: actions,
                                     onForward: { sharing.show(items: $0) }, compact: true)
                        }
                        if store.files.count > 4 {
                            Button(String(localized: "+\(store.files.count - 4)")) { allFiles = true }
                                .buttonStyle(NotchiButtonStyle(.secondary)).help(String(localized: "All files"))
                        }
                    }.padding(.horizontal, 2).padding(.vertical, 4)
                }.frame(height: PanelLayout.chipStripHeight)
            }
            if let prompt = currentActions.heavyPrompt, shownJob != nil {
                HStack {
                    Text(prompt.estimate).font(Typography.caption).help(String(localized: "Large images downsample before export"))
                    Spacer()
                    Button(String(localized: "Cancel")) { currentActions.cancel() }.buttonStyle(NotchiButtonStyle(.secondary))
                    Button(String(localized: "Start")) { currentActions.startHeavy() }.buttonStyle(NotchiButtonStyle(.primary))
                }.frame(height: PanelLayout.actionRowHeight)
            } else if let job = shownJob, job.phase == .running {
                HStack {
                    ProgressRing(progress: currentActions.progress, isComplete: false, isIndeterminate: currentActions.isIndeterminate, size: 22)
                    Text(NotchiAttention.short(job.message)).font(Typography.caption)
                    Spacer()
                    Button(String(localized: "Cancel")) { currentActions.cancel() }.buttonStyle(NotchiButtonStyle(.destructive))
                }.frame(height: PanelLayout.actionRowHeight)
            } else if store.hasError, let message = store.message {
                HStack {
                    Text(message).font(Typography.caption).foregroundStyle(Color.coral).lineLimit(2).help(message)
                    Spacer()
                    Button { store.hasError = false; store.message = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(NotchiButtonStyle(.icon)).accessibilityLabel(String(localized: "Dismiss error"))
                }.frame(height: PanelLayout.actionRowHeight)
            } else if let job = shownJob, job.phase == .failure {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(job.error ?? String(localized: "Action failed")).foregroundStyle(Color.coral)
                        if let detail = currentActions.preflightBlock?.detail { Text(detail).foregroundStyle(Color.secondaryText) }
                    }.font(Typography.caption).lineLimit(2).fixedSize(horizontal: false, vertical: true).help(job.error ?? "")
                    Spacer()
                    if currentActions.preflightBlock != nil { ShowLimitsLink() }
                    else if currentActions.needsICloudDownload {
                        Button(String(localized: "Download")) { currentActions.downloadAndRetry(store: store) }.buttonStyle(NotchiButtonStyle(.primary))
                        Button { if let job = shownJob, let item = store.files.first(where: { $0.id == job.itemID }) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) } } label: { Image(systemName: "folder") }
                            .buttonStyle(NotchiButtonStyle(.icon)).help(String(localized: "Download Now in Finder"))
                            .accessibilityLabel(String(localized: "Show in Finder"))
                    } else {
                        Button(String(localized: "Retry")) { currentActions.retry(store: store) }.buttonStyle(NotchiButtonStyle(.secondary))
                    }
                    dismissResult
                }.frame(height: PanelLayout.actionRowHeight)
            } else if shouldShowResult, let result = shownJob?.result, result.unchangedURL != nil {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.mint)
                    Text(result.message).font(Typography.caption)
                    Text(ByteCountFormatter.string(fromByteCount: result.beforeBytes, countStyle: .file)).font(Typography.mono).foregroundStyle(Color.secondaryText)
                    Spacer()
                    dismissResult
                }.frame(height: PanelLayout.actionRowHeight)
            } else if shouldShowResult, let comparison = shownJob?.result?.comparison {
                HStack {
                    CountUpSavings(comparison: comparison, compact: true).help(comparison.description)
                    Spacer(minLength: 0)
                    if let url = currentActions.outputURL {
                        Button(String(localized: "Finder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                            .buttonStyle(NotchiButtonStyle(.secondary))
                    }
                    dismissResult
                }.frame(height: PanelLayout.actionRowHeight)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        if let item = store.activeItem ?? store.files.last {
                            PillButton(title: String(localized: "Send"), symbol: "paperplane") {
                                sharing.show(items: store.selectedItems.isEmpty ? [item] : store.selectedItems)
                            }
                            ForEach(Array(ActionCatalog.actions(for: item, selected: store.selectedItems).enumerated()), id: \.element.id) { index, action in
                                ActionChip(action: action, index: index) { actions.request(action, item: item, store: store) }
                                    .disabled(actions.job(for: item.id)?.phase == .running || (action.isCompression && item.isCompressed))
                                    .help(action.isCompression && item.isCompressed ? String(localized: "Already compressed") : action.title.localized)
                            }
                            PillButton(title: String(localized: "Get link"), symbol: "link") { links.show(item) }
                        } else {
                            teaser("Compress", icon: "arrow.down.right.and.arrow.up.left")
                            teaser("Convert", icon: "arrow.triangle.2.circlepath")
                            teaser("Send", icon: "paperplane")
                        }
                    }.padding(.vertical, 4).padding(.horizontal, 2)
                }.frame(height: PanelLayout.actionRowHeight)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let warning = store.retentionWarning {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(Color.sunnyYellow)
                    .help(warning).accessibilityLabel(warning)
                    .offset(y: 12)
            }
        }
        .popover(isPresented: $allFiles) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 118))], spacing: 12) {
                    ForEach(Array(store.files.enumerated()), id: \.element.id) { index, file in
                        FileCard(file: file, index: index, store: store, actions: actions, onForward: { sharing.show(items: $0); allFiles = false })
                    }
                }.padding(16)
            }.frame(width: 420, height: 320).background(Color.ink).preferredColorScheme(.dark)
        }
        .background(SwipeRemovalMonitor {
            guard !actions.isBusy, let id = store.hoveredID, let item = store.files.first(where: { $0.id == id }) else { return false }
            store.animateRemoval(item); return true
        })
    }
    private var shouldShowResult: Bool {
        guard let job = shownJob, job.phase == .success,
              let item = store.activeItem ?? store.files.last else { return false }
        return job.itemID == item.id || job.result?.outputs.contains(item.url) == true
    }
    private var dismissResult: some View {
        Button { currentActions.dismissResult() } label: { Image(systemName: "xmark") }
            .buttonStyle(NotchiButtonStyle(.icon))
            .help(String(localized: "Dismiss result"))
            .accessibilityLabel(String(localized: "Dismiss result"))
    }
    private func teaser(_ title: String, icon: String) -> some View {
        Label(title.localized, systemImage: icon).font(Typography.button).foregroundStyle(Color.paper)
            .padding(.horizontal, 8).padding(.vertical, 5).background(Color.shelfSurface, in: Capsule())
            .opacity(0.4).accessibilityLabel(String(localized: "Add files to \(title.localized)"))
    }
    private func eta(_ seconds: Double?) -> String {
        guard let seconds, seconds.isFinite else { return "estimating…" }
        return seconds < 60 ? String(localized: "~\(max(1, Int(seconds.rounded())))s left") : String(localized: "~\(Int(ceil(seconds / 60)))m left")
    }
}

private struct ActionChip: View {
    let action: NativeFileAction
    let index: Int
    let run: () -> Void
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        PillButton(title: action.title, symbol: action.icon, action: run)
            .scaleEffect(reduceMotion || visible ? 1 : 0.7)
            .opacity(visible ? 1 : 0)
            .task {
                try? await Task.sleep(for: .seconds(Double(index) * Motion.cardStagger))
                if !Task.isCancelled { withAnimation(reduceMotion ? nil : Animations.bouncy) { visible = true } }
            }
    }
}
