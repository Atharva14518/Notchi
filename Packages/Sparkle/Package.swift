// swift-tools-version:5.9
import PackageDescription
// Built from the official checksummed Sparkle 2.10.0 distribution by
// Scripts/bootstrap_release_tools.sh, including all upstream helpers/notices.
let package = Package(name: "NotchiSparkle", platforms: [.macOS(.v14)], products: [
    .library(name: "Sparkle", targets: ["Sparkle"])
], targets: [.binaryTarget(name: "Sparkle", path: "Sparkle.xcframework")])
