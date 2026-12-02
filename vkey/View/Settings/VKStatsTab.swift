//
//  VKStatsTab.swift
//  vkey — Tab "Thống kê & Sao lưu" (cache phrase stats trong @State thay vì tính trong body).
//

import AppKit
import Defaults
import SwiftUI

struct VKStatsTab: View {
  @Default(.autoBackupOnUpgrade) private var autoBackup
  @Default(.statisticsEnabled) private var statsEnabled

  @State private var summary: UsageSummary?
  @State private var historical: [UsageSummary] = []
  @State private var topVNPhrases: [WordCount] = []
  @State private var meaningfulPhrases: [WordCount] = []
  @State private var typoLog: [UsageStatistics.TypoLogEntry] = []
  @State private var topENPhrases: [WordCount] = []
  @State private var backupStatus = ""
  @State private var diagnosticStatus = ""
  @State private var detailCategory: TopWordsDetailCategory?
  @State private var section: StatsSection = .stats

  private enum StatsSection: Hashable { case stats, backup }

  private struct StatTile: Identifiable {
    let id = UUID()
    let label: String
    let value: Int
    let color: Color
    let pct: Double
  }

  private var statTiles: [StatTile] {
    guard let s = summary, s.wordsTotal > 0 else { return [] }
    let total = Double(s.wordsTotal)
    return [
      StatTile(label: "Từ đã gõ", value: s.wordsTotal, color: VK.Color.brand, pct: 1),
      StatTile(label: "Giữ tiếng Việt", value: s.wordsKeptVietnamese, color: VK.Color.success,
               pct: Double(s.wordsKeptVietnamese) / total),
      StatTile(label: "Khôi phục tiếng Anh", value: s.wordsRestoredEnglish, color: VK.Color.info,
               pct: Double(s.wordsRestoredEnglish) / total),
      StatTile(label: "Tự sửa lỗi gõ", value: s.typoCorrectionsApplied, color: VK.Color.ink200,
               pct: Double(s.typoCorrectionsApplied) / total),
      StatTile(label: "Smart Switch kích hoạt", value: s.smartSwitchFires, color: VK.Color.gold,
               pct: Double(s.smartSwitchFires) / total),
    ]
  }

  private var topVN: [WordCount] {
    (summary?.topVietnameseWords ?? []).filter {
      UsageStatistics.isCleanTopWord($0.word, category: .vietnamese)
    }
  }

  private var topEN: [WordCount] {
    (summary?.topEnglishWords ?? []).filter {
      UsageStatistics.isCleanTopWord($0.word, category: .english)
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: VK.Space.s6) {
      VKRowGroup {
        VKToggleRow(
          icon: "chart.bar.fill", iconColor: VK.Color.brand,
          label: "Ghi nhận thống kê sử dụng",
          hint: "Chỉ lưu trên máy này. Dùng cho số liệu tuần, gợi ý và xếp hạng tự sửa.",
          isOn: $statsEnabled)
      }

      VKSegmented(
        selection: $section,
        options: [(.stats, "Thống kê"), (.backup, "Sao lưu & riêng tư")])

      switch section {
      case .stats:
        statsContent
      case .backup:
        backupSection
        privacySection
      }
    }
    .onAppear(perform: refresh)
    .sheet(item: $detailCategory) { category in
      TopWordsDetailSheet(
        category: category,
        words: detailWords(for: category),
        onDelete: { word in
          UsageStatistics.shared.removeTopEntry(word: word, category: category.statCategory)
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: refresh)
        },
        onDismiss: { detailCategory = nil }
      )
    }
  }

  // MARK: - Thống kê

  @ViewBuilder
  private var statsContent: some View {
    if !statsEnabled {
      VKEmptyState(
        systemImage: "chart.bar",
        title: "Thống kê đang tắt",
        message: "Bật “Ghi nhận thống kê sử dụng” ở trên để xem số liệu tuần này.")
    } else if let s = summary, s.wordsTotal > 0 {
      weekAggregateSection(s)

      wordListSection("Từ tiếng Việt dùng nhiều", words: topVN, detail: .vietnamese)
      wordListSection("Cụm từ bạn hay dùng", words: meaningfulPhrases,
                      detail: .meaningfulPhrases,
                      hint: "Cụm 2–3 âm tiết có nghĩa, tính qua nhiều tuần; giúp tự sửa chọn đúng từ. ◆ = từ ghép trong từ điển.",
                      badge: { AutocorrectDictionary.shared.containsPhrase($0.split(separator: " ").map(String.init)) ? "◆" : nil })
      wordListSection("Từ ngoài tiếng Việt dùng nhiều", words: topEN, detail: .english)
      wordListSection("Cụm từ ngoài tiếng Việt dùng nhiều", words: topENPhrases,
                      detail: .englishPhrases)
      typoLogSection
      topAppsSection
      historicalSection
      VKGroupHint("Sao lưu, chẩn đoán và xoá dữ liệu nằm ở thẻ “Sao lưu & riêng tư”; đề xuất từ điển cá nhân ở tab Chính tả. Mọi số liệu chỉ lưu trên máy này.")
    } else {
      VKEmptyState(
        systemImage: "chart.bar",
        title: "Chưa có số liệu tuần này",
        message: "Số liệu sẽ xuất hiện sau khi bạn gõ một lúc. Mọi số liệu chỉ lưu trên máy này.")
    }
  }

  private func weekAggregateSection(_ s: UsageSummary) -> some View {
    VStack(alignment: .leading, spacing: VK.Space.s2) {
      HStack {
        Text("Tuần này")
          .font(VK.Font.sans(13, .semibold))
          .foregroundStyle(VK.Color.fg2)
          .accessibilityAddTraits(.isHeader)
        Spacer()
        Text(s.weekId).font(.vk(.small)).foregroundStyle(VK.Color.fgMuted)
      }
      .padding(.horizontal, 4)

      LazyVGrid(
        columns: Array(repeating: GridItem(.flexible(), spacing: VK.Space.s2), count: 3),
        spacing: VK.Space.s2
      ) {
        ForEach(statTiles) { tile in
          VStack(alignment: .leading, spacing: 4) {
            Text(tile.value.formatted())
              .font(VK.Font.sans(22, .bold))
              .foregroundStyle(VK.Color.fg1)
              .monospacedDigit()
            Text(tile.label)
              .font(.vk(.small))
              .foregroundStyle(VK.Color.fgMuted)
              .lineLimit(2)
              .fixedSize(horizontal: false, vertical: true)
            GeometryReader { geo in
              ZStack(alignment: .leading) {
                Capsule().fill(VK.Color.subtleFill)
                Capsule().fill(tile.color)
                  .frame(width: max(3, geo.size.width * tile.pct))
              }
            }
            .frame(height: 3)
            .padding(.top, 4)
          }
          .padding(.horizontal, 14).padding(.vertical, 12)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(VKCardBackground())
          .accessibilityElement(children: .combine)
        }
      }
    }
  }

  @ViewBuilder
  private func wordListSection(
    _ title: String,
    words: [WordCount],
    detail: TopWordsDetailCategory,
    hint: String? = nil,
    badge: @escaping (String) -> String? = { _ in nil }
  ) -> some View {
    if !words.isEmpty {
      let actionTitle = words.count > 10 ? "Xem tất cả" : "Quản lý"
      VStack(alignment: .leading, spacing: VK.Space.s2) {
        HStack {
          Text(title)
            .font(VK.Font.sans(13, .semibold))
            .foregroundStyle(VK.Color.fg2)
            .accessibilityAddTraits(.isHeader)
          Spacer()
          Button("\(actionTitle) ›") { detailCategory = detail }
            .buttonStyle(.plain)
            .font(.vk(.small))
            .foregroundStyle(VK.Color.brandText)
            .accessibilityLabel("\(actionTitle): \(title)")
        }
        .padding(.horizontal, 4)

        VKFlowLayout(spacing: 6) {
          ForEach(words.prefix(10), id: \.word) { wc in
            HStack(spacing: 6) {
              if let mark = badge(wc.word) {
                Text(mark)
                  .font(VK.Font.sans(9))
                  .foregroundStyle(VK.Color.brandText)
                  .accessibilityLabel("từ ghép")
              }
              Text(wc.word)
                .font(VK.Font.sans(13))
                .foregroundStyle(VK.Color.fg1)
                .lineLimit(1)
              Text("\(wc.count)")
                .font(VK.Font.sans(11.5))
                .foregroundStyle(VK.Color.fgMuted)
                .monospacedDigit()
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(
              Capsule().fill(VK.Color.subtleFill)
                .overlay(Capsule().strokeBorder(VK.Color.border1, lineWidth: 1)))
          }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(VKCardBackground())
        if let hint { VKGroupHint(hint) }
      }
    }
  }

  @ViewBuilder
  private var topAppsSection: some View {
    if let apps = summary?.topApps, !apps.isEmpty {
      let shown = Array(apps.prefix(5))
      let peak = Double(max(1, shown.map(\.count).max() ?? 1))
      VKSection("Ứng dụng dùng nhiều") {
        VKRowGroup {
          ForEach(shown, id: \.word) { wc in
            let name = RunningAppsLookup.displayName(for: wc.word)
            HStack(spacing: VK.Space.s3) {
              RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(VK.Color.tileAccent(VK.Color.gold))
                .frame(width: 22, height: 22)
                .overlay(
                  Text(String(name.prefix(1)).uppercased())
                    .font(VK.Font.sans(11, .bold)).foregroundStyle(.white))
              Text(name)
                .font(VK.Font.sans(13)).foregroundStyle(VK.Color.fg1)
                .lineLimit(1).truncationMode(.middle)
              Spacer(minLength: 8)
              ZStack(alignment: .leading) {
                Capsule().fill(VK.Color.subtleFill)
                Capsule().fill(VK.Color.brand)
                  .frame(width: 160 * Double(wc.count) / peak)
              }
              .frame(width: 160, height: 6)
              Text(wc.count.formatted())
                .font(VK.Font.sans(12.5)).foregroundStyle(VK.Color.fg2)
                .monospacedDigit()
                .frame(width: 56, alignment: .trailing)
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
          }
        }
      }
    }
  }

  @ViewBuilder
  private var typoLogSection: some View {
    if !typoLog.isEmpty {
      VKSection("Đã tự sửa tuần này") {
        VKRowGroup {
          ForEach(typoLog.prefix(15)) { entry in
            HStack(spacing: VK.Space.s3) {
              Text(entry.raw)
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundStyle(VK.Color.fgMuted)
              Image(systemName: "arrow.right").font(.vk(.micro)).foregroundStyle(VK.Color.fg3)
              Text(entry.corrected).font(VK.Font.sans(13, .medium)).foregroundStyle(VK.Color.fg1)
              Spacer(minLength: 8)
              Text("×\(entry.count)")
                .font(VK.Font.sans(12)).foregroundStyle(VK.Color.fg2).monospacedDigit()
              VKButton(title: "Không sửa nữa", variant: .secondary, size: .sm) {
                InputProcessor.rememberTypoCorrectionException(entry.raw)
                UsageStatistics.shared.removeTypoLogEntry(raw: entry.raw, corrected: entry.corrected)
                typoLog.removeAll { $0.id == entry.id }
              }
              .help("Thêm “\(entry.raw)” vào danh sách chữ không tự sửa (tab Chính tả).")
            }
            .padding(.horizontal, 14).padding(.vertical, 7)
          }
        }
        VKGroupHint("Sửa sai? Nhấn ⌫ ngay sau khi vkey tự sửa để trả lại chữ cũ, hoặc bấm “Không sửa nữa”.")
      }
    }
  }

  @ViewBuilder
  private var historicalSection: some View {
    if !historical.isEmpty {
      VKSection("Các tuần trước") {
        VKRowGroup {
          ForEach(Array(historical.prefix(4)), id: \.weekId) { week in
            HStack(spacing: VK.Space.s3) {
              Text(week.weekId).font(VK.Font.sans(13, .medium))
                .foregroundStyle(VK.Color.fg1)
              Spacer(minLength: 8)
              Text("giữ Việt \(week.wordsKeptVietnamese) · khôi phục Anh \(week.wordsRestoredEnglish)")
                .font(VK.Font.sans(11.5)).foregroundStyle(VK.Color.fgMuted)
              Text("\(week.wordsTotal.formatted()) từ")
                .font(VK.Font.sans(12.5)).foregroundStyle(VK.Color.fg2)
                .monospacedDigit()
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
          }
        }
      }
    }
  }

  // MARK: - Sao lưu & riêng tư

  private var backupSection: some View {
    VKSection("Sao lưu và khôi phục dữ liệu cá nhân") {
      VKRowGroup {
        VKToggleRow(
          icon: "externaldrive.fill", iconColor: VK.Color.brand,
          label: "Hỏi sao lưu khi cập nhật ứng dụng", isOn: $autoBackup)
      }
      HStack {
        VKButton(title: "Xuất dữ liệu cá nhân", icon: "square.and.arrow.up",
                 variant: .secondary, fullWidth: true, action: exportData)
        VKButton(title: "Nhập từ tệp sao lưu", icon: "square.and.arrow.down",
                 variant: .secondary, fullWidth: true, action: importData)
      }
      if !backupStatus.isEmpty { VKGroupHint(backupStatus) }
      VKGroupHint("Tệp JSON gồm cài đặt, macro, từ điển cá nhân, Smart Switch và thống kê. Tất cả lưu cục bộ, không gửi đi đâu.")
    }
  }

  private var privacySection: some View {
    VKSection("Quyền riêng tư & chẩn đoán") {
      VKGroupHint("Dữ liệu chỉ lưu cục bộ tại ~/Library/Application Support/vkey/stats/. Không có yêu cầu mạng nào.")
      HStack {
        VKButton(title: "Xuất chẩn đoán thống kê", icon: "stethoscope",
                 variant: .secondary, size: .sm, action: exportDiagnostic)
        Spacer()
        VKButton(title: "Xoá toàn bộ dữ liệu thống kê", icon: "trash",
                 variant: .danger, size: .sm, action: clearStats)
      }
      if !diagnosticStatus.isEmpty { VKGroupHint(diagnosticStatus) }
    }
  }

  // MARK: - Data helpers

  private func refresh() {
    summary = UsageStatistics.shared.currentWeekSummary()
    historical = UsageStatistics.shared.historicalSummaries()
    meaningfulPhrases = UsageStatistics.shared.meaningfulTopPhrases(minScore: 2, limit: 100)
    typoLog = UsageStatistics.shared.typoCorrectionLogThisWeek()
    topVNPhrases = UsageStatistics.shared.aggregatedTopVietnamesePhrases(
      minWords: 2, maxWords: 3, threshold: 3)
    topENPhrases = UsageStatistics.shared.aggregatedTopEnglishPhrases(
      minWords: 2, maxWords: 3, threshold: 3)
  }

  private func detailWords(for category: TopWordsDetailCategory) -> [WordCount] {
    switch category {
    case .vietnamese:        return topVN
    case .english:           return topEN
    case .vietnamesePhrases: return topVNPhrases
    case .meaningfulPhrases: return meaningfulPhrases
    case .englishPhrases:    return topENPhrases
    }
  }

  // MARK: - Actions

  private func exportDiagnostic() {
    let report = UsageStatistics.shared.diagnosticReport()
    let url = FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Desktop/vkey-stats-diagnostic.txt")
    do {
      try report.write(to: url, atomically: true, encoding: .utf8)
      diagnosticStatus = "Đã lưu: \(url.lastPathComponent) (Desktop)"
    } catch {
      diagnosticStatus = "Lỗi xuất: \(error.localizedDescription)"
    }
  }

  private func clearStats() {
    let alert = NSAlert()
    alert.messageText = "Xoá toàn bộ thống kê?"
    alert.informativeText = "Không thể hoàn tác. Các từ đã thêm vào từ điển cá nhân vẫn giữ nguyên."
    alert.addButton(withTitle: "Xoá")
    alert.addButton(withTitle: "Huỷ")
    alert.alertStyle = .warning
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    UsageStatistics.shared.clearAll()
    refresh()
  }

  private func exportData() {
    guard let result = FileExportService.exportJSON(
      UserDataMigration.currentExport(),
      defaultFileName: "vkey-backup.json")
    else { return }
    switch result {
    case .success:
      backupStatus = "Đã xuất dữ liệu cá nhân."
    case .failure(let error):
      backupStatus = "Lỗi xuất: \(error.localizedDescription)"
    }
  }

  private func importData() {
    guard let url = FileExportService.chooseOpenURL(allowedContentTypes: [.json]) else { return }
    do {
      _ = try UserDataMigration.loadFrom(url)
      backupStatus = "Đã nhập dữ liệu. Khởi động lại app để áp dụng đầy đủ."
    } catch {
      backupStatus = "Lỗi nhập: \(error.localizedDescription)"
    }
  }
}

// MARK: - Flow layout

/// Bố cục chip tự xuống dòng khi hết chỗ ngang.
private struct VKFlowLayout: Layout {
  var spacing: CGFloat = 6

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    arrange(in: proposal.width ?? .infinity, subviews: subviews).size
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    let result = arrange(in: bounds.width, subviews: subviews)
    for (i, origin) in result.origins.enumerated() {
      subviews[i].place(
        at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
        proposal: .unspecified)
    }
  }

  private func arrange(in width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
    var origins: [CGPoint] = []
    var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
    for sub in subviews {
      let size = sub.sizeThatFits(.unspecified)
      if x > 0, x + size.width > width {
        x = 0
        y += rowH + spacing
        rowH = 0
      }
      origins.append(CGPoint(x: x, y: y))
      x += size.width + spacing
      rowH = max(rowH, size.height)
      maxX = max(maxX, x - spacing)
    }
    return (CGSize(width: maxX, height: y + rowH), origins)
  }
}
