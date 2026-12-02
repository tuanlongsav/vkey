//
//  VKStatsTab.swift
//  vkey — Tab "Thống kê & Sao lưu" (cache phrase stats trong @State thay vì tính trong body).
//

import AppKit
import Defaults
import SwiftUI

struct VKStatsTab: View {
  @Default(.autoBackupOnUpgrade) var autoBackup
  @Default(.statisticsEnabled) var statsEnabled

  @State var summary: UsageSummary?
  @State var historical: [UsageSummary] = []
  @State private var topVNPhrases: [WordCount] = []
  @State var meaningfulPhrases: [WordCount] = []
  @State var typoLog: [UsageStatistics.TypoLogEntry] = []
  @State var topENPhrases: [WordCount] = []
  @State var backupStatus = ""
  @State var diagnosticStatus = ""
  @State var detailCategory: TopWordsDetailCategory?
  @State private var section: StatsSection = .stats

  private enum StatsSection: Hashable { case stats, backup }

  var topVN: [WordCount] {
    (summary?.topVietnameseWords ?? []).filter {
      UsageStatistics.isCleanTopWord($0.word, category: .vietnamese)
    }
  }

  var topEN: [WordCount] {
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

  // MARK: - Data helpers

  func refresh() {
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

}
