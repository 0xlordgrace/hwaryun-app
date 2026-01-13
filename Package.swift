// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "HwaryunApp",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "HwaryunApp",
            targets: ["HwaryunApp"]
        ),
    ],
    dependencies: [
        // Async algorithms for throttling/debouncing WebSocket updates
        .package(url: "https://github.com/apple/swift-async-algorithms", from: "1.0.0"),
    ],
    targets: [
        .target(
            name: "HwaryunApp",
            dependencies: [
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
            ],
            path: "Sources",
            resources: [
                .process("Resources/config.json")
            ]
        ),
        .testTarget(
            name: "HwaryunAppTests",
            dependencies: ["HwaryunApp"],
            path: "Tests"
        ),
    ]
)
