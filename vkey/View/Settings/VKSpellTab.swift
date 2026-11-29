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
      VKSection("Kiểm tra chính tả") {
        VKRowGroup {
          VKToggleRow(
            icon: "checkmark.seal.fill", iconColor: VK.Color.success,
            label: "Kiểm tra chính tả khi gõ", isOn: $spellCheck)
          if spellCheck {
            VKToggleRow(label: "Gợi ý sửa lỗi", isOn: $suggestion)
              .vkChildRow()
            if suggestion {
              VKToggleRow(label: "Tự sửa khi tin cậy cao", isOn: $autoApply)
                .vkChildRow()
            }
          }
        }
      }

      if spellCheck {
        unknownWordSection
        restoreSection
        personalDictSection
        advancedSection
      }
    }
    .sheet(isPresented: $showingDictEditor) {
      PersonalDictionaryEditorView()
    }
  }

  // MARK: Từ lạ

  private var unknownWordSection: some View {
    VKSection("Từ lạ") {
      VKGroupHint("Chữ có dấu nhưng không phải âm tiết tiếng Việt, ví dụ “thoàng”.")
      Grid(horizontalSpacing: VK.Space.s2, verticalSpacing: VK.Space.s2) {
        ForEach(0..<((UnknownSyllablePolicy.allCases.count + 1) / 2), id: \.self) { row in
          GridRow {
            ForEach(UnknownSyllablePolicy.allCases.dropFirst(row * 2).prefix(2), id: \.self) { policy in
              policyCard(policy)
            }
          }
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel("Cách xử lý từ lạ")
    }
  }

  private func policyCard(_ policy: UnknownSyllablePolicy) -> some View {
    let selected = unknownPolicy == policy
    let shape = RoundedRectangle(cornerRadius: VK.Radius.lg, style: .continuous)
    return Button {
      unknownPolicy = policy
    } label: {
      HStack(alignment: .top, spacing: 10) {
        Circle()
          .strokeBorder(selected ? VK.Color.brand : VK.Color.fgMuted, lineWidth: selected ? 5 : 2)
          .frame(width: 16, height: 16)
          .padding(.top, 1)
        VStack(alignment: .leading, spacing: 3) {
          HStack(spacing: 6) {
            Text(policy.title)
              .font(VK.Font.sans(13.5, .semibold))
              .foregroundStyle(VK.Color.fg1)
            if policy == .restoreRaw {
              Text("Mặc định")
                .font(VK.Font.sans(10.5, .semibold))
                .foregroundStyle(VK.Color.brandText)
            }
          }
          Text(policy.detail)
            .font(.vk(.small))
            .foregroundStyle(VK.Color.fgMuted)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 14).padding(.vertical, 12)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .background(VKCardBackground())
      .overlay(
        shape.strokeBorder(VK.Color.brand, lineWidth: selected ? 2 : 0))
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .vkFocusRing(radius: VK.Radius.lg)
    .accessibilityAddTraits(selected ? [.isSelected] : [])
  }

  // MARK: Khôi phục tiếng Anh

  private var restoreSection: some View {
    VKSection("Khôi phục tiếng Anh") {
      VKRowGroup {
        VKToggleRow(
          icon: "arrow.uturn.backward", iconColor: VK.Color.info,
          label: "Tự khôi phục từ tiếng Anh",
          hint: "Nhấn dấu cách sau “tẽt” sẽ trả lại “text”.",
          isOn: $spaceRestore)
        if spaceRestore {
          VKRow(label: "Khi một từ hợp cả hai", hint: "“of”, “if”, “see”…") {
            VKSegmented(
              selection: $restorePolicy,
              options: [
                (.vietnameseFirst, "Ưu tiên Việt"),
                (.balanced, "Cân bằng"),
                (.englishFirst, "Ưu tiên Anh"),
              ])
          }
          .vkChildRow()
        }
      }
    }
  }

  // MARK: Từ điển cá nhân

  private var personalDictSection: some View {
    VKSection("Từ điển cá nhân") {
      VKRowGroup {
        VKRow(
          icon: "character.book.closed.fill", iconColor: VK.Color.gold,
          label: "Dùng từ điển cá nhân",
          hint: "Từ cho phép, từ giữ nguyên và từ chặn của riêng bạn."
        ) {
          HStack(spacing: VK.Space.s3) {
            VKButton(title: "Quản lý…", variant: .secondary, size: .sm) {
              showingDictEditor = true
            }
            Toggle("Dùng từ điển cá nhân", isOn: $personalDict)
              .labelsHidden()
              .toggleStyle(.vk)
          }
        }
        VKToggleRow(label: "Đề xuất thêm từ mỗi tuần", isOn: $weeklyFeedback)
          .vkChildRow()
      }
    }
  }

  // MARK: Nâng cao

  private var advancedSection: some View {
    DisclosureGroup {
      VKRowGroup {
        VKToggleRow(
          icon: "character.book.closed", iconColor: VK.Color.ink200,
          label: "Dùng từ điển tham chiếu Anh – Việt",
          hint: spaceRestore ? nil : "Chỉ có tác dụng khi bật tự khôi phục từ tiếng Anh.",
          isOn: $useRefDict)
      }
      .padding(.top, VK.Space.s2)
    } label: {
      Text("Nâng cao")
        .font(VK.Font.sans(13, .semibold))
        .foregroundStyle(VK.Color.fg2)
    }
  }
}
