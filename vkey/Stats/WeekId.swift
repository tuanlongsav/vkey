//
//  WeekId.swift
//  vkey
//
//  Mã tuần ISO-8601 dạng "YYYY-Www" (năm theo tuần, có năm 53 tuần) — dùng cho
//  tệp thống kê theo tuần, phản hồi từ điển hằng tuần và suy giảm mô hình.
//  `now:` tiêm được để test. `public` vì là giá trị mặc định của `WeekBucket.init`.
//

import Foundation

public enum WeekId {
  /// Mã tuần ISO của `date` ("2026-W53"), theo múi giờ hiện tại.
  public static func string(for date: Date) -> String {
    let cal = Calendar(identifier: .iso8601)
    let year = cal.component(.yearForWeekOfYear, from: date)
    let week = cal.component(.weekOfYear, from: date)
    return String(format: "%04d-W%02d", year, week)
  }

  public static func current(now: Date = Date()) -> String {
    string(for: now)
  }

  /// 23:59:59 Chủ nhật cuối tuần ISO chứa `now`.
  public static func endOfWeek(containing now: Date = Date()) -> Date {
    var cal = Calendar(identifier: .iso8601)
    cal.firstWeekday = 2  // Monday — matches ISO
    let comps = cal.dateComponents(
      [.yearForWeekOfYear, .weekOfYear, .weekday, .hour, .minute, .second],
      from: now
    )
    var endComps = DateComponents()
    endComps.yearForWeekOfYear = comps.yearForWeekOfYear
    endComps.weekOfYear = comps.weekOfYear
    endComps.weekday = 1  // Sunday in ISO is the last day of the week
    endComps.hour = 23
    endComps.minute = 59
    endComps.second = 59
    return cal.date(from: endComps) ?? now
  }

  /// Đúng dạng ISO ("2026-W21") — an toàn để làm tên file.
  public static func isValid(_ weekId: String) -> Bool {
    weekId.range(of: #"^[0-9]{4}-W[0-9]{2}\z"#, options: .regularExpression) != nil
  }

  /// Số tuần ISO giữa hai mã "YYYY-Www" (b sau a); `nil` nếu không đọc được.
  public static func weeksBetween(_ a: String, _ b: String) -> Int? {
    func date(_ id: String) -> Date? {
      let parts = id.split(separator: "-")
      guard parts.count == 2, let year = Int(parts[0]),
            parts[1].hasPrefix("W"), let week = Int(parts[1].dropFirst()) else { return nil }
      var c = DateComponents()
      c.yearForWeekOfYear = year
      c.weekOfYear = week
      c.weekday = 2
      return Calendar(identifier: .iso8601).date(from: c)
    }
    guard let da = date(a), let db = date(b) else { return nil }
    let days = Calendar(identifier: .iso8601).dateComponents([.day], from: da, to: db).day ?? 0
    return days / 7
  }
}
