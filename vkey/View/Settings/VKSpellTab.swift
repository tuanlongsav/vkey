//
//  VKSpellTab.swift
//  vkey — Tab "Chính tả".
//

import Defaults
import SwiftUI

struct VKSpellTab: View {
  @Default(.spellCheckEnabled) private var spellCheck
  @Default(.suggestionEnabled) private var suggestion
  @Default(.autoApplyHighConfidenceSuggestion) private var autoApply
  @Default(.personalDictionaryEnabled) private var personalDict
  @Default(.autoPersonalDictFeedback) private var weeklyFeedback
  @Default(.englishAutoRestoreEnabled) private var spaceRestore
  @Default(.restorePolicy) private var restorePolicy
  @Default(.useEnVnReference) private var useRefDict
  @Default(.unknownSyllablePolicy) private var unknownPolicy

  @State private var showingDictEditor = false

  var body: some View {
    VStack(alignment: .leading, spacing: VK.Space.s6) {
      VKSection("Cấu hình kiểm tra chính tả") {
        VKRowGroup {
          VKToggleRow(
            icon: "checkmark.seal.fill", iconColor: VK.Color.success,
            label: "Kiểm tra chính tả", isOn: $spellCheck)
          if spellCheck {
            VKToggleRow(
              icon: "lightbulb.fill", iconColor: VK.Color.gold,
              label: "Gợi ý sửa lỗi chính tả", isOn: $suggestion)
            if suggestion {
              VKToggleRow(
                icon: "wand.and.stars", iconColor: VK.Color.info,
                label: "Tự động sửa khi tin cậy cao", isOn: $autoApply)
            }
            VKToggleRow(
              icon: "person.fill", iconColor: VK.Color.ink200,
              label: "Sử dụng từ điển cá nhân", isOn: $personalDict)
            VKRow(
              icon: "character.book.closed.fill", iconColor: VK.Color.brand,
              label: "Từ điển cá nhân"
            ) {
              VKButton(title: "Quản lý", icon: "slider.horizontal.3", variant: .secondary, size: .sm) {
                showingDictEditor = true
              }
            }
            VKToggleRow(
              icon: "arrow.clockwise", iconColor: VK.Color.brand,
              label: "Tự động đề xuất hàng tuần",
              hint: "Học từ thống kê sử dụng để gợi ý bổ sung từ điển.",
              isOn: $weeklyFeedback)
          }
        }
      }

      if spellCheck {
        VKSection("Tự động khôi phục tiếng Anh · Space Restore") {
          VKRowGroup {
            VKToggleRow(
              icon: "return", iconColor: VK.Color.info,
              label: "Tự động khôi phục tiếng Anh", isOn: $spaceRestore)
            if spaceRestore {
              VKRow(
                icon: "slider.horizontal.3", iconColor: VK.Color.ink200,
                label: "Chính sách khôi phục"
              ) {
                VKSegmented(
                  selection: $restorePolicy,
                  options: [
                    (.vietnameseFirst, "Ưu tiên VI"),
                    (.balanced, "Cân bằng"),
                    (.englishFirst, "Ưu tiên EN"),
                  ])
              }
              VKToggleRow(
                icon: "character.book.closed.fill", iconColor: VK.Color.gold,
                label: "Dùng từ điển tham chiếu Anh – Việt", isOn: $useRefDict)
            }
          }
          VKGroupHint("Lựa chọn cách xử lý với các từ mơ hồ giữa tiếng Việt và tiếng Anh (ví dụ: 'of', 'if', 'see', 'tee').")
        }

        VKSection("Từ lạ") {
          VKRowGroup {
            VKRow(
              icon: "questionmark.circle.fill", iconColor: VK.Color.gold,
              label: "Từ lạ"
            ) {
              Menu {
                ForEach(UnknownSyllablePolicy.allCases, id: \.self) { policy in
                  Button {
                    unknownPolicy = policy
                  } label: {
                    if policy == unknownPolicy {
                      Label(policy.title, systemImage: "checkmark")
                    } else {
                      Text(policy.title)
                    }
                  }
                }
              } label: {
                Text(unknownPolicy.title)
                  .font(VK.Font.sans(12, .medium))
                  .padding(.horizontal, 10).frame(height: 24)
                  .background(Capsule().fill(VK.Color.bgSunken))
              }
              .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
          }
          VKGroupHint(unknownPolicy.detail)
        }
      }
    }
    .sheet(isPresented: $showingDictEditor) {
      PersonalDictionaryEditorView()
    }
  }
}
