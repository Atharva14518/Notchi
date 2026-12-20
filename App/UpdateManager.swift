import AppKit
import Combine
import Sparkle

/// EdDSA authenticity is independent of Gatekeeper notarization. No automatic
/// installation: users review Sparkle's update UI before replacing the app.
@MainActor
final class UpdateManager: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = UpdateManager()
    @Published private(set) var available = false
    @Published var message: String?
    @Published var automatic: Bool {
        didSet {
            UserDefaults.standard.set(automatic, forKey: "notchi.automaticUpdates")
            controller?.updater.automaticallyChecksForUpdates = automatic
        }
    }
    private var controller: SPUStandardUpdaterController?
    private override init() { automatic = UserDefaults.standard.bool(forKey: "notchi.automaticUpdates"); super.init() }
    func start() {
        guard controller == nil else { return }
        guard let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String,
              let url = URL(string: feed), url.scheme == "https",
              let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
              Data(base64Encoded: key)?.count == 32 else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
        self.controller = controller
        do {
            try controller.updater.start()
            controller.updater.automaticallyChecksForUpdates = automatic
            controller.updater.automaticallyDownloadsUpdates = false
            available = true
        } catch { message = String(localized: "Updates unavailable. Try again later.") }
    }
    func updaterShouldRelaunchApplication(_ updater: SPUUpdater) -> Bool {
        !IntentRuntime.shared.actions.isBusy && !IntentRuntime.shared.store.isImporting
            && IntentRuntime.shared.canChangeShelf()
    }
    func check() {
        guard !IntentRuntime.shared.actions.isBusy else {
            message = String(localized: "Finish the current action first."); return
        }
        guard let controller, available else {
            message = String(localized: "Updates aren’t configured in this build."); return
        }
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }
}
