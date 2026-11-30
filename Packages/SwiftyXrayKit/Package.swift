// swift-tools-version: 6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "SwiftyXrayKit",
    platforms: [
        .iOS(.v15),
        .macOS(.v13)
    ],
    products: [
      .library(
        name: "SwiftyXrayKit",
        targets: ["SwiftyXrayKit"]
      ),
    ],
    dependencies: [],
    targets: [
      .binaryTarget(
        name: "LibXray",
        url: "https://github.com/mihoillo/InternalChumpySwift/releases/download/core-v26.10.31.2/LibXray.xcframework.zip",
        checksum: "b7f9cb9edd29d2b3888e8aa1bfb80c61083eb315bdac93c77b0b17c51ca4f1b9"
      ),
      .target(
        name: "SwiftyXrayKit",
        dependencies: ["LibXray"],
        path: "Sources/SwiftyXrayKit",
        // Swift 5 language mode: the kit's thread code predates Swift 6
        // strict-concurrency requirements (@Sendable Thread closures).
        swiftSettings: [
          .swiftLanguageMode(.v5)
        ],
        linkerSettings: [
          .linkedLibrary("resolv")
        ]
      )
    ]
)
