// swift-tools-version:5.9
import PackageDescription
// Only the official static Sentry artifact, avoiding the upstream manifest's
// downloads of unused UIKit/AppKit/ARM64e/ObjC dynamic variants. Bytes and SHA
// match getsentry/sentry-cocoa tag 9.30.2, Package.swift.
let package = Package(name: "NotchiSentry", platforms: [.macOS(.v14)], products: [
    .library(name: "Sentry", targets: ["Sentry", "SentryLinker"])
], targets: [
    .binaryTarget(name: "Sentry", path: "Sentry.xcframework"),
    .target(name: "SentryLinker", linkerSettings: [.linkedLibrary("c++")])
])
