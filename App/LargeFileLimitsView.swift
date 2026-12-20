import SwiftUI

struct LargeFileLimitsView: View {
    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
            GridRow { Text(String(localized: "Type")); Text(String(localized: "Smooth")); Text(String(localized: "Maximum")) }.foregroundStyle(Color.secondaryText)
            ForEach(Limits.Kind.allCases, id: \.self) { kind in
                GridRow {
                    Text(kind.rawValue.capitalized.localized)
                    Text(Limits.label(Limits.files[kind]!.smoothMax))
                    Text(Limits.label(Limits.files[kind]!.heavyMax))
                }
            }
            GridRow { Text(String(localized: "PDF pages")); Text(Limits.pdfSmoothPages.formatted()); Text(String(localized: "Streamed")) }
            GridRow { Text(String(localized: "Image pixels")); Text(String(localized: "\(Limits.imageTileThreshold / Limits.MB) MP tiled")); Text(String(localized: "\(Limits.imageMaxPixels / Limits.MB) MP")) }
        }.font(Typography.caption).foregroundStyle(Color.paper)
    }
}
struct ShowLimitsLink: View {
    @AppStorage("notchi.showLimits") private var requested = false
    var body: some View {
        SettingsLink { Text(String(localized: "Show limits")) }
            .simultaneousGesture(TapGesture().onEnded { requested = true; NSApp.activate(ignoringOtherApps: true) })
            .buttonStyle(NotchiButtonStyle(.secondary))
    }
}
