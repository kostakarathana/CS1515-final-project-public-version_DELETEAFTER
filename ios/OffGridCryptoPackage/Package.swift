// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OffGridCrypto",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "OffGridCrypto", targets: ["OffGridCrypto"]),
    ],
    targets: [
        .target(
            name: "OffGridCrypto",
            path: "Sources/OffGridCrypto"
        ),
    ]
)
