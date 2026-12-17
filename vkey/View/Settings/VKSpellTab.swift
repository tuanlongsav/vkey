//
//  VKSpellTab.swift
//  vkey — Tab "Chính tả".
//

import Defaults
import SwiftUI
import VKeyCore

struct VKSpellTab: View {
  @Default(.spellCheckEnabled) private var spellCheck
  @Default(.autoTypoCorrection) private var autoTypo
  @Default(.autoApplyHighConfidenceSuggestion) private var autoApply
  @Default(.phraseRetroCorrection) private var retroCorrection
  @Default(.adjacentKeyCorrection) private var adjacentKey
  @Default(.realWordHabitCorrection) private var realWordHabit
  @Default(.personalDictionaryEnabled) private var personalDict
  @Default(.autoPersonalDictFeedback) private var weeklyFeedback
  @Default(.englishAutoRestoreEnabled) private var spaceRestore
  @Default(.restorePolicy) private var restorePolicy
  @Default(.useEnVnReference) private var useRefDict
  @Default(.unknownSyllablePolicy) private var unknownPolicy
  @Default(.freeMarkModeEnabled) private var freeMark
  @Default(.statisticsEnabled) private var statsEnabled
  @Default(.pendingDictSuggestions) private var pendingSuggestions
  @Default(.typoCorrectionExceptions) private var typoExceptions

  @State private var showingDictEditor = false
  @State private var showingSuggestionSheet = false
  @State private var showingTypoExceptions = false
  @State private var isComputingFeedback = false
  @State private var feedbackStatus = ""

  var body: some View {
    VStack(alignment: .leading, spacing: VK.Space.s6) {
      VKSection("Kiểm tra chính tả") {
        VKRowGroup {
          VKToggleRow(
            icon: "checkmark.seal.fill", iconColor: VK.Color.success,
            label: "Kiểm tra chính tả khi gõ",
            hint: "Xét từng từ khi nhấn dấu cách hoặc dấu câu.",
            isOn: $spellCheck)
        }
      }

      autoCorrectSection

      if spellCheck {
        unknownWordSection
        restoreSection
        personalDictSection
      }
    }
    .sheet(isPresented: $showingDictEditor) {
      PersonalDictionaryEditorView()
    }
    .sheet(isPresented: $showingSuggestionSheet) {
      PersonalDictSuggestionSheet()
    }
    .sheet(isPresented: $showingTypoExceptions) {
      TypoExceptionsSheet()
    }
  }

  // MARK: Tự sửa

  private var autoCorrectSection: some View {
    VKSection("Tự sửa") {
      VKRowGroup {
        VKToggleRow(
          icon: "sparkles", iconColor: VK.Color.brand,
          label: "Khi đang gõ",
          hint: "thfi → thì · veeitj → việt · phuowgn → phương",
          isOn: $autoTypo)
        VKToggleRow(
          icon: "wand.and.stars", iconColor: VK.Color.info,
          label: "Khi xuống từ",
          hint: spellCheck
            ? "khoongg → không · nhà cuwwar → nhà cửa. Nhấn ⌫ ngay sau để hoàn tác."
            : "Cần bật Kiểm tra chính tả.",
          isOn: $autoApply)
          .disabled(!spellCheck)
        VKToggleRow(
          icon: "arrow.uturn.backward", iconColor: VK.Color.info,
          label: "Sửa cả từ trước theo cụm",
          hint: "Từ trước gõ hỏng, từ sau làm rõ cụm: hojc sinh → học sinh. ⌫ ngay sau trả lại cả hai từ.",
          isOn: $retroCorrection)
          .disabled(!spellCheck || !autoApply)
          .vkChildRow()
        VKToggleRow(
          icon: "keyboard", iconColor: VK.Color.info,
          label: "Sửa gõ nhầm phím bên cạnh",
          hint: "Chỉ khi chữ sửa ghép đúng cụm với từ trước: hanhj phuc → hạnh phúc · bạn gef → bạn bè.",
          isOn: $adjacentKey)
          .disabled(!spellCheck || !autoApply)
          .vkChildRow()
        VKToggleRow(
          icon: "person.text.rectangle", iconColor: VK.Color.info,
          label: "Sửa từ có thật theo thói quen",
          hint: statsEnabled
            ? "Từ gõ ra có thật nhưng lạc cụm, còn cụm bạn hay gõ chỉ khác một phím: tương tựu → tương tự."
            : "Cần bật Thống kê (vkey học cụm bạn hay gõ từ đó).",
          isOn: $realWordHabit)
          .disabled(!spellCheck || !autoApply || !statsEnabled)
          .vkChildRow()
        VKRow(label: "Chữ không tự sửa", hint: "Chữ bạn đã hai lần hoàn tác bằng ⌫ ngay sau khi tự sửa.") {
          VKButton(title: "Xem (\(typoExceptions.count))…", variant: .secondary, size: .sm) {
            showingTypoExceptions = true
          }
        }
        .vkChildRow()
      }
    }
  }

  // MARK: Từ lạ

  private var unknownWordSection: some View {
    VKSection("Từ lạ") {
      VKGroupHint(freeMark
        ? "Đang không áp dụng: “Cho phép âm tiết ngoài từ điển” (tab Chung) đang bật."
        : "Chữ có dấu nhưng không phải âm tiết tiếng Việt, ví dụ “thoàng”. Chữ lạ do gõ lặp phím (“cuaar”) được tự sửa nếu bật Tự sửa khi xuống từ.")
      Grid(horizontalSpacing: VK.Space.s2, verticalSpacing: VK.Space.s2) {
        ForEach(0..<((UnknownSyllablePolicy.allCases.count + 1) / 2), id: \.self) { row in
          GridRow {
            ForEach(UnknownSyllablePolicy.allCases.dropFirst(row * 2).prefix(2), id: \.self) { policy in
              policyCard(policy)
            }
          }
        }
      }
      .disabled(freeMark)
      .opacity(freeMark ? 0.5 : 1)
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
          VKToggleRow(
            label: "Dùng từ điển tham chiếu Anh – Việt",
            hint: "Nhận thêm ~3.000 từ tiếng Anh có nghĩa tiếng Việt.",
            isOn: $useRefDict)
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
        VKRow(
          label: "Tính đề xuất từ thống kê",
          hint: statsEnabled ? "Cần ≥ 5 lần gõ thống nhất cho mỗi từ." : "Cần bật thống kê (tab Thống kê)."
        ) {
          HStack(spacing: VK.Space.s2) {
            VKButton(
              title: isComputingFeedback ? "Đang tính…" : "Tính ngay",
              variant: .secondary, size: .sm, action: runCompute
            )
            .disabled(!statsEnabled || isComputingFeedback)
            VKButton(title: "Xem (\(pendingSuggestions.count))", variant: .secondary, size: .sm) {
              showingSuggestionSheet = true
            }
            .disabled(pendingSuggestions.isEmpty)
          }
        }
        .vkChildRow()
      }
      if !feedbackStatus.isEmpty { VKGroupHint(feedbackStatus) }
    }
  }

  private func runCompute() {
    guard !isComputingFeedback else { return }
    isComputingFeedback = true
    UsageStatistics.shared.performWeeklyFeedbackAsync { _, count in
      isComputingFeedback = false
      feedbackStatus = count == 0
        ? "Chưa có đề xuất — cần ≥ 5 lần gõ thống nhất cho mỗi từ."
        : "Đã tính được \(count) đề xuất. Bấm “Xem” để chốt thêm."
    }
  }
}
