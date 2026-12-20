import SwiftUI

/// Gatekeeper runs before our process. Detect only states we can actually
/// observe; never claim we can diagnose a pre-launch Gatekeeper denial.
struct InstallReadinessView: View {
    private let onDiskImage = Bundle.main.bundleURL.path.hasPrefix("/Volumes/")
    var body: some View {
        if onDiskImage {
            VStack(alignment: .leading, spacing: 12) {
                Label(String(localized: "Install before setup"), systemImage: "externaldrive.badge.exclamationmark")
                    .font(Typography.heading).foregroundStyle(Color.coral)
                Text(String(localized: "Drag Notchi into Applications in the disk image. Quit this copy, eject the image, then open Notchi from Applications. Grant Accessibility to that installed copy."))
                Button(String(localized: "Open Applications")) {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications", isDirectory: true))
                }.buttonStyle(NotchiButtonStyle(.secondary))
            }.padding(16).background(Color.shelfSurface, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}
