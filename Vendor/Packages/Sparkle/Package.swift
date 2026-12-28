// swift-tools-version:5.3
import PackageDescription

// Sparkle 2.5.2 is vendored locally using the exact xcframework from
// Sparkle-for-Swift-Package-Manager.zip (SHA-256 48ffac5d4477bf8be814c369b5c1b5a6b35e05f5e4fa473bd5b5c41d90846a99)
// so package resolution performs no network fetch.
let package = Package(
    name: "Sparkle",
    platforms: [.macOS(.v10_11)],
    products: [
        .library(
            name: "Sparkle",
            targets: ["Sparkle"])
    ],
    targets: [
        .binaryTarget(
            name: "Sparkle",
            path: "Artifacts/Sparkle.xcframework"
        )
    ]
)
