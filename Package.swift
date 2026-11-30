// swift-tools-version:6.4

import PackageDescription

let package = Package(
  name: "itunes_json",
  platforms: [
    .macOS(.v27),
    .iOS(.v27),
  ],
  products: [
    .library(name: "iTunes", targets: ["iTunes"]),
    .executable(name: "tunes", targets: ["tunes"]),
  ],
  dependencies: [
    .package(url: "https://github.com/apple/swift-argument-parser", exact: "1.8.2"),
    .package(
      url: "https://github.com/bolsinga/GitLibrary",
      revision: "6f864b4ede54069daa6f5a25888e4c1121208f22"),
    .package(url: "https://github.com/bolsinga/PackageBuildInfo", exact: "3.0.1"),
    .package(url: "https://github.com/apple/swift-collections.git", exact: "1.7.1"),
    .package(url: "https://github.com/apple/swift-log", exact: "1.17.2"),
  ],
  targets: [
    // SQLite3 is in the SDK on Apple platforms. Elsewhere it is the system library.
    .systemLibrary(name: "CSQLite", providers: [.apt(["libsqlite3-dev"])]),
    .target(
      name: "iTunes",
      dependencies: [
        .product(name: "ArgumentParser", package: "swift-argument-parser"),
        .product(name: "OrderedCollections", package: "swift-collections"),
        .product(name: "GitLibrary", package: "GitLibrary"),
        .product(name: "Logging", package: "swift-log", condition: .when(platforms: [.linux])),
        .target(name: "CSQLite", condition: .when(platforms: [.linux])),
      ],
      plugins: [.plugin(name: "PackageBuildInfoPlugin", package: "PackageBuildInfo")]),
    .testTarget(name: "iTunesTests", dependencies: ["iTunes"]),
    .executableTarget(name: "tunes", dependencies: [.byName(name: "iTunes")]),
  ]
)
