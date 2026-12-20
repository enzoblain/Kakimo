// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "KakimoKit",
  platforms: [.macOS(.v26)],
  products: [
    .library(name: "KakimoKit", targets: ["KakimoKit"])
  ],
  targets: [
    .target(name: "KakimoKit", resources: [.copy("Resources/Plugins")]),
    .testTarget(
      name: "KakimoKitTests", dependencies: ["KakimoKit"], resources: [.copy("Resources")]
    ),
  ]
)
