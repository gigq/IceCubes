// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "BlueskyClient",
  platforms: [
    .iOS(.v18),
    .macOS(.v14),
    .visionOS(.v1),
  ],
  products: [
    .library(name: "BlueskyClient", targets: ["BlueskyClient"]),
  ],
  dependencies: [
    .package(name: "SocialCore", path: "../SocialCore"),
    .package(url: "https://github.com/MasterJ93/ATProtoKit", exact: "0.33.3"),
  ],
  targets: [
    .target(
      name: "BlueskyClient",
      dependencies: [
        .product(name: "SocialCore", package: "SocialCore"),
        .product(name: "ATProtoKit", package: "ATProtoKit"),
      ],
      swiftSettings: [
        .swiftLanguageMode(.v6),
      ]
    ),
    .testTarget(
      name: "BlueskyClientTests",
      dependencies: ["BlueskyClient"],
      swiftSettings: [
        .swiftLanguageMode(.v6),
      ]
    ),
  ]
)
