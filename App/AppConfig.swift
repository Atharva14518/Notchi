import Foundation

enum AppConfig {
    static let appName = "Notchi"
    static var wordmark: String { appName.lowercased() }
    static var releaseVersion: String { releaseVersion(in: Bundle.main.infoDictionary ?? [:]) }
    static var buildNumber: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?" }
    static func releaseVersion(in info: [String: Any]) -> String {
        info["NotchiReleaseVersion"] as? String ?? info["CFBundleShortVersionString"] as? String ?? "?"
    }
}

extension String {
    /// Dynamic labels such as preset names use the same catalog as SwiftUI.
    var localized: String { Bundle.main.localizedString(forKey: self, value: self, table: "Localizable") }
}
