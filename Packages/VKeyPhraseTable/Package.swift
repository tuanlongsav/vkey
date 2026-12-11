// swift-tools-version: 5.10
//
// VKeyPhraseTable — bảng cụm tự sửa (`CompactPhraseTable`, GĐ6) tách thành gói riêng để LUÔN
// biên dịch tối ưu, kể cả ở cấu hình Debug. Ở `-Onone`, mã con trỏ viết tay của bảng chậm hơn
// `Dictionary` (thư viện chuẩn vốn đã tối ưu) ~45% mỗi lần tra; biên dịch `-O` thì nhanh hơn cả ở
// Debug. Số đo: `Tools/probe/README.md`, mục "GĐ6". Chỉ dùng Foundation / Darwin.

import PackageDescription

let package = Package(
  name: "VKeyPhraseTable",
  platforms: [.macOS(.v14)],
  products: [
    .library(name: "VKeyPhraseTable", targets: ["VKeyPhraseTable"]),
  ],
  targets: [
    .target(
      name: "VKeyPhraseTable",
      path: "Sources/VKeyPhraseTable",
      // Cờ tối ưu đứng sau `-Onone` của Xcode nên thắng. Gói cục bộ được phép `unsafeFlags`.
      swiftSettings: [.unsafeFlags(["-O"])]
    ),
  ],
  swiftLanguageVersions: [.v5]
)
