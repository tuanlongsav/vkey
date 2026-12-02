// swift-tools-version: 5.10
//
// VKeyCore — lõi gõ tiếng Việt thuần Foundation (Engine / Input / KeyLayout).
// Ranh giới cứng: gói không phụ thuộc AppKit, Defaults hay Bundle của app; mọi
// cài đặt đi vào qua tham số (`EngineOptions`, `TypingEnvironment`,
// `SpellDecisionConfig`). App `vkey` và `vkeyTests` dùng product `VKeyCore`.

import PackageDescription

let package = Package(
  name: "VKeyCore",
  platforms: [.macOS(.v14)],
  products: [
    .library(name: "VKeyCore", targets: ["VKeyCore"]),
  ],
  targets: [
    .target(
      name: "VKeyCore",
      path: "Sources/VKeyCore"
    ),
  ],
  // Tools 5.10 gọi là `swiftLanguageVersions` (đổi tên `swiftLanguageModes` từ tools 6.0).
  swiftLanguageVersions: [.v5]
)
