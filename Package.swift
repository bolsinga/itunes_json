// swift-tools-version:6.4

import PackageDescription

var products: [Product] = [
  .library(name: "iTunes", targets: ["iTunes"]),
  .library(name: "iTunesArchive", targets: ["iTunesArchive"]),
  .executable(name: "tunes", targets: ["tunes"]),
]

/// Every Swift target treats its warnings as errors, in `swift build`, `swift test` and Xcode, so a
/// warning cannot land. This covers the warnings inside a macro such as `#expect`, which
/// `-warnings-as-errors` on the command line does not.
let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

var targets: [Target] = [
  // SQLite3 is in the SDK on Apple platforms. Elsewhere it is the system library.
  .systemLibrary(name: "CSQLite", providers: [.apt(["libsqlite3-dev"])]),
  .target(
    name: "iTunesArchive",
    dependencies: [
      .product(name: "OrderedCollections", package: "swift-collections"),
      .product(name: "Logging", package: "swift-log", condition: .when(platforms: [.linux])),
      .target(name: "CSQLite", condition: .when(platforms: [.linux])),
    ],
    swiftSettings: strict,
    plugins: [.plugin(name: "PackageBuildInfoPlugin", package: "PackageBuildInfo")]),
  .target(
    name: "iTunes",
    dependencies: [
      .product(name: "ArgumentParser", package: "swift-argument-parser"),
      .product(name: "GitLibrary", package: "GitLibrary"),
      "iTunesArchive",
    ],
    swiftSettings: strict),
  .testTarget(
    name: "iTunesArchiveTests", dependencies: ["iTunesArchive"], path: "Tests/iTunesArchive",
    swiftSettings: strict),
  .testTarget(
    name: "iTunesTests", dependencies: ["iTunes"], path: "Tests/iTunes", swiftSettings: strict),
  .executableTarget(
    name: "tunes", dependencies: [.byName(name: "iTunes")], swiftSettings: strict),
]

// SwiftUI is not on Linux, so `iTunesUI` is declared only when the manifest is built on macOS.
#if os(macOS)
  products.append(.library(name: "iTunesUI", targets: ["iTunesUI"]))
  // The words of the window are localized, in the String Catalog of the target. The command line
  // tools are not.
  targets.append(
    .target(
      name: "iTunesUI", dependencies: ["iTunesArchive"],
      resources: [.process("Localizable.xcstrings")], swiftSettings: strict))
  targets.append(
    .testTarget(
      name: "iTunesUITests", dependencies: ["iTunesUI"], path: "Tests/iTunesUI",
      swiftSettings: strict))
#endif

let package = Package(
  name: "itunes_json",
  defaultLocalization: "en",
  platforms: [
    .macOS(.v27),
    .iOS(.v27),
    .tvOS(.v27),
  ],
  products: products,
  dependencies: [
    .package(url: "https://github.com/apple/swift-argument-parser", exact: "1.8.2"),
    .package(url: "https://github.com/bolsinga/GitLibrary", exact: "3.1.0"),
    .package(url: "https://github.com/bolsinga/PackageBuildInfo", exact: "3.0.1"),
    .package(url: "https://github.com/apple/swift-collections.git", exact: "1.7.1"),
    .package(url: "https://github.com/apple/swift-log", exact: "1.17.2"),
  ],
  targets: targets
)
