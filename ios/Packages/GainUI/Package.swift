// swift-tools-version: 6.2
// GainUI: design tokens and shared SwiftUI views.
import PackageDescription

let package = Package(
  name: "GainUI",
  defaultLocalization: "en",
  platforms: [.iOS(.v26), .watchOS(.v26)],
  products: [
    .library(name: "GainUI", targets: ["GainUI"])
  ],
  dependencies: [
    .package(path: "../GainCore")
  ],
  targets: [
    .target(
      name: "GainUI",
      dependencies: ["GainCore"],
      resources: [.process("Resources")],
      swiftSettings: [.swiftLanguageMode(.v6)]
    )
  ]
)
