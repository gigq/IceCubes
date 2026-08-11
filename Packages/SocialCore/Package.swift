// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "SocialCore",
  defaultLocalization: "en",
  platforms: [
    .iOS(.v18),
    .macOS(.v14),
    .visionOS(.v1),
  ],
  products: [
    .library(name: "SocialCore", targets: ["SocialCore"]),
  ],
  targets: [
    .target(
      name: "SocialCore",
      swiftSettings: [
        .swiftLanguageMode(.v6),
      ]
    ),
    .testTarget(
      name: "SocialCoreTests",
      dependencies: ["SocialCore"],
      swiftSettings: [
        .swiftLanguageMode(.v6),
      ]
    ),
  ]
)
