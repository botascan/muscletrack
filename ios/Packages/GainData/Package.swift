// swift-tools-version: 6.2
// GainData: SwiftData models, repositories, LogService, import/export, backup, seed.
import PackageDescription

let package = Package(
  name: "GainData",
  // macOS is declared only so `swift test` runs on the development Mac.
  platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
  products: [
    .library(name: "GainData", targets: ["GainData"])
  ],
  dependencies: [
    .package(path: "../GainCore")
  ],
  targets: [
    .target(
      name: "GainData",
      dependencies: ["GainCore"],
      swiftSettings: [.swiftLanguageMode(.v6)],
      linkerSettings: [.linkedLibrary("sqlite3")]
    ),
    .testTarget(
      name: "GainDataTests",
      dependencies: ["GainData", "GainCore"],
      resources: [.copy("Resources")],
      swiftSettings: [.swiftLanguageMode(.v6)]
    ),
  ]
)
