//
//  MacroSuggestionSheet.swift
//  vkey
//
//  Sheet gợi ý macro từ các từ/cụm tiếng Việt gõ ≥10 lần trong Thống kê.
//

import Defaults
import SwiftUI
import VKeyCore

struct MacroSuggestionSheet: View {
  @Environment(\.dismiss) private var dismiss
  @Default(.macros) private var macros

  @State private var suggestions: [MacroSuggestionItem] = []

  var body: some View {
    VKSheetScaffold(
      title: "Gợi ý macro từ Thống kê",
      subtitle: "Các từ và cụm từ bạn gõ ≥10 lần. Sửa cột \"Viết tắt\" nếu muốn rồi bấm \"Thêm\".",
      width: 520,
      height: 460
    ) {
      if suggestions.isEmpty {
        VKEmptyState(
          systemImage: "text.badge.plus",
          title: "Chưa có gợi ý",
          message: "Gõ nhiều hơn để vkey học thói quen của bạn."
        )
      } else {
        Table($suggestions) {
          TableColumn("Từ") { $suggestion in
            Text(suggestion.word)
              .foregroundStyle(suggestion.added ? VK.Color.fg2 : VK.Color.fg1)
          }
          TableColumn("Số lần") { $suggestion in
            Text("\(suggestion.count)")
              .foregroundStyle(VK.Color.fg2)
              .monospacedDigit()
          }
          .width(60)
          TableColumn("Viết tắt") { $suggestion in
            TextField("viết tắt", text: $suggestion.from)
              .textFieldStyle(.roundedBorder)
              .disabled(suggestion.added)
          }
          TableColumn("") { $suggestion in
            Button(suggestion.added ? "Đã thêm" : "Thêm") {
              addMacro(suggestion)
            }
            .disabled(suggestion.added || suggestion.from.isEmpty)
          }
          .width(70)
        }
      }
    } footer: {
      Button("Thêm tất cả", action: addAllPending)
        .disabled(suggestions.allSatisfy { $0.added || $0.from.isEmpty })

      Spacer()

      Button("Đóng") { dismiss() }
        .keyboardShortcut(.defaultAction)
    }
    .onAppear(perform: load)
  }

  private func load() {
    let words = UsageStatistics.shared.aggregatedTopVietnameseWords(threshold: 10)
    let phrases = UsageStatistics.shared.aggregatedTopVietnamesePhrases(threshold: 10)
    suggestions = MacroShortcutGenerator.generateSuggestions(
      phrases: phrases, words: words, existingMacros: macros)
  }

  private func addMacro(_ suggestion: MacroSuggestionItem) {
    guard let idx = suggestions.firstIndex(where: { $0.id == suggestion.id }) else { return }
    guard let macro = MacroShortcutGenerator.makeMacro(
      from: suggestions[idx].from, word: suggestion.word, existingMacros: macros)
    else { return }
    macros.insert(macro, at: 0)
    suggestions[idx].added = true
  }

  private func addAllPending() {
    for s in suggestions where !s.added && !s.from.isEmpty {
      addMacro(s)
    }
  }
}
