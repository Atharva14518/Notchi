import SwiftUI

struct FeedbackView: View {
    @State private var includeLog = false
    @State private var preview = false
    private var report: String { Diagnostics.shared.supportReport(includeLog: includeLog) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NotchiToggle(String(localized: "Include redacted log"), isOn: $includeLog)
                .help(String(localized: "Only session event codes. No files or paths."))
            HStack {
                Button(String(localized: "Preview report")) { preview.toggle() }
                Button(String(localized: "Send feedback")) { openComposer() }
                    .help(String(localized: "Review on GitHub before posting publicly."))
            }
            if preview {
                Text(report).font(Typography.caption).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private func openComposer() {
        // Opens a draft only. No issue or diagnostic is submitted automatically.
        var components = URLComponents(string: "https://github.com/Atharva14518/Notchi/issues/new")!
        components.queryItems = [URLQueryItem(name: "title", value: "Feedback"),
                                 URLQueryItem(name: "body", value: "Please describe what happened:\n\n\n---\n" + report)]
        if let url = components.url { NSWorkspace.shared.open(url) }
    }
}
