// swift-tools-version: 6.0
import PackageDescription

// Pure Foundation logic shared by the app and widget extension.
// No SwiftData, SwiftUI or UIKit here, so `swift test` runs on a Mac host
// (or Linux) without a simulator.
let package = Package(
    name: "NestieCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "NestieCore", targets: ["NestieCore"]),
    ],
    targets: [
        .target(name: "NestieCore"),
        .testTarget(name: "NestieCoreTests", dependencies: ["NestieCore"]),
    ],
    swiftLanguageModes: [.v6]
)
