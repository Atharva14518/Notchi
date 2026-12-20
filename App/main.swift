import SwiftUI

// Branch before SwiftUI's App initialization: native Vision/graphics work must
// not wait on an App initializer that never completes in a headless worker.
if CommandLine.arguments.contains("--notchi-worker") {
    HeavyWorkerMain.run()
} else {
    NotchiApp.main()
}
