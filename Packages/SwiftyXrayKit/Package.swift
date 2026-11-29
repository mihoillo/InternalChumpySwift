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
        url: "https://github.com/mihoillo/InternalChumpySwift/releases/download/core-v26.10.31/LibXray.xcframework.zip",
        checksum: "2a2d4808594e072a7a914c3cac5d12aeba54a4d9432df7a2383c9454d2060c91"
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
