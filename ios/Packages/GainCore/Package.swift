// swift-tools-version: 6.2
// GainCore: pure coaching and nutrition logic. Foundation only, deterministic, no I/O.
import PackageDescription

let package = Package(
  name: "GainCore",
  // macOS is declared only so `swift test` runs on the development Mac.
  platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
  products: [
    .library(name: "GainCore", targets: ["GainCore"])
  ],
  targets: [
    .target(
      name: "GainCore",
      swiftSettings: [.swiftLanguageMode(.v6)]
    ),
    .testTarget(
      name: "GainCoreTests",
      dependencies: ["GainCore"],
      swiftSettings: [.swiftLanguageMode(.v6)]
    ),
  ]
)
