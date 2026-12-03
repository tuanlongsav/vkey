//
//  VKMacroTab.swift
//  vkey — Tab "Macro".
//

import Defaults
import SwiftUI
import UniformTypeIdentifiers
import VKeyCore

struct VKMacroTab: View {
  @Default(.macroEnabled) private var macroEnabled
  @Default(.macros) private var macros
  @State private var showingSuggestion = false
  @State private var importStatus = ""

  var body: some View {
    VStack(alignment: .leading, spacing: VK.Space.s6) {
      VKSection {
        VKRowGroup {
          VKToggleRow(
            icon: "square.and.pencil", iconColor: VK.Color.brand,
            label: "Bật / Tắt Macro",
            hint: "Gõ phần \"Viết tắt\" rồi nhấn cách hoặc dấu câu, vkey thay bằng \"Cụm dài\".",
            isOn: $macroEnabled)
        }
      }

      VKSection("Danh sách macro") {
        VKRowGroup {
          HStack {
            Text("Viết tắt").font(VK.Font.sans(12, .semibold)).foregroundStyle(VK.Color.fgMuted)
              .frame(width: 120, alignment: .leading)
            Text("Cụm dài").font(VK.Font.sans(12, .semibold)).foregroundStyle(VK.Color.fgMuted)
              .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: 28)
          }
          .padding(.horizontal, VK.Space.s4)
          .padding(.vertical, 9)

          if macros.isEmpty {
            VKEmptyState(
              systemImage: "text.badge.plus",
              title: "Chưa có macro nào",
              message: "Thêm cụm viết tắt đầu tiên — vkey sẽ tự bung khi bạn gõ.",
              actionTitle: "Thêm macro",
              action: { macros.append(Macro(from: "", to: "")) })
          } else {
            ForEach($macros) { $m in
              HStack(spacing: VK.Space.s3) {
                TextField("vt", text: $m.from)
                  .textFieldStyle(.plain)
                  .font(.vk(.monoSm))
                  .foregroundStyle(VK.Color.accent)
                  .frame(width: 120, alignment: .leading)
                TextField("Cụm dài", text: $m.to)
                  .textFieldStyle(.plain)
                  .font(VK.Font.sans(13.5))
                  .foregroundStyle(VK.Color.fg1)
                  .frame(maxWidth: .infinity, alignment: .leading)
                VKIconButton(
                  systemName: "trash",
                  label: m.from.isEmpty ? "Xoá macro" : "Xoá macro \(m.from)",
                  tint: VK.Color.danger, size: 28
                ) {
                  macros.removeAll { $0.id == m.id }
                }
              }
              .padding(.horizontal, VK.Space.s4).padding(.vertical, 9)
            }
          }
        }

        HStack {
          VKButton(title: "Thêm", icon: "plus", variant: .primary, size: .sm) {
            macros.append(Macro(from: "", to: ""))
          }
          VKButton(title: "Xuất", icon: "square.and.arrow.up", variant: .secondary, size: .sm, action: exportMacros)
          VKButton(
            title: "Xuất UniKey", icon: "doc.plaintext", variant: .secondary, size: .sm,
            action: exportMacrosText)
          VKButton(title: "Nhập", icon: "square.and.arrow.down", variant: .secondary, size: .sm, action: importMacros)
          Spacer()
          Text("\(macros.count) macro")
            .font(.vk(.small)).foregroundStyle(VK.Color.fgMuted)
        }
        .padding(.top, 2)

        if !importStatus.isEmpty {
          VKGroupHint(importStatus)
        }
      }

      VKSection {
        VKRowGroup {
          VKRow(
            icon: "lightbulb.fill", iconColor: VK.Color.gold,
            label: "Gợi ý từ thường gõ",
            hint: "Đề xuất viết tắt cho các từ bạn gõ nhiều lần."
          ) {
            VKButton(title: "Xem & thêm", variant: .secondary, size: .sm) {
              showingSuggestion = true
            }
          }
        }
      }
    }
    .sheet(isPresented: $showingSuggestion) {
      MacroSuggestionSheet()
    }
  }

  private func exportMacros() {
    guard let result = FileExportService.exportJSON(macros, defaultFileName: "vkey-macros.json")
    else { return }
    switch result {
    case .success:
      importStatus = "Đã xuất \(macros.count) macro."
    case .failure(let error):
      importStatus = "Lỗi xuất: \(error.localizedDescription)"
    }
  }

  /// Tệp `.txt` dạng UniKey / OpenKey (`tắt:đầy đủ`) — xem `MacroTextFormat`.
  private func exportMacrosText() {
    guard let url = FileExportService.chooseSaveURL(
      defaultFileName: "vkey-macros.txt", allowedContentTypes: [.plainText])
    else { return }
    let result = MacroTextFormat.export(macros)
    do {
      try result.data.write(to: url, options: .atomic)
      importStatus = "Đã xuất \(result.written) macro dạng UniKey/OpenKey"
        + (result.skipped > 0 ? ", bỏ \(result.skipped) macro có dấu : hoặc xuống dòng." : ".")
    } catch {
      importStatus = "Lỗi xuất: \(error.localizedDescription)"
    }
  }

  /// Nhập JSON của vkey hoặc `.txt` UniKey / OpenKey; cả hai gộp như nhau (bỏ qua trùng).
  private func importMacros() {
    guard let url = FileExportService.chooseOpenURL(allowedContentTypes: [.json, .plainText])
    else { return }
    do {
      let data = try Data(contentsOf: url)
      let imported: [Macro]
      var invalidLines = 0
      var duplicateLines = 0
      if url.pathExtension.lowercased() == "json" {
        imported = try JSONDecoder().decode([Macro].self, from: data)
      } else {
        let parsed = try MacroTextFormat.parse(data)
        guard !parsed.isLegacyVIQR else {
          importStatus = "Tệp dùng mã VIQR. Hãy xuất lại macro ở dạng Unicode UTF-8 rồi nhập lại."
          return
        }
        imported = parsed.macros
        invalidLines = parsed.invalidLines
        duplicateLines = parsed.duplicateLines
      }
      let merged = MacroTextFormat.mergeSkippingDuplicates(existing: macros, imported: imported)
      if merged.added > 0 { macros = merged.macros }
      let duplicates = duplicateLines + merged.duplicates
      let invalid = invalidLines + merged.invalid
      var results = ["Đã thêm \(merged.added) macro"]
      if duplicates > 0 { results.append("bỏ qua \(duplicates) mục trùng") }
      if invalid > 0 { results.append("bỏ qua \(invalid) mục không hợp lệ") }
      importStatus = results.joined(separator: ", ") + "."
    } catch MacroTextFormat.ParseError.unreadableEncoding {
      importStatus = "Lỗi nhập: tệp không phải UTF-8 hoặc UTF-16."
    } catch {
      importStatus = "Lỗi nhập: \(error.localizedDescription)"
    }
  }
}
