//
//  LexiconUpdateClient.swift
//  vkey
//
//  Quản lý gói cập nhật từ điển (lưu/đọc trên đĩa, kiểm tra an toàn L1/L2/L4,
//  tải nền từ GitHub và giãn nhịp kiểm tra 24h / 15 phút khi lỗi mạng).
//  Tách ra khỏi `LexiconManager` để tách biệt tầng mạng/ổ đĩa với snapshot tra cứu.
//

import Defaults
import Foundation

final class LexiconUpdateClient {
  /// Endpoint used by `checkAndPromptForDictionaryUpdate`.
  ///
  /// 1.6.2+: chuyển từ GitHub Contents API (`api.github.com/repos/.../contents/...`)
  /// sang `raw.githubusercontent.com` để:
  /// - **Bỏ giới hạn 1 MB** của Contents API (raw returns base64 cho file lớn).
  ///   Quan trọng khi dictionary mở rộng lên hàng chục nghìn entries.
  /// - **Không bị rate limit 60/h** của API anonymous (raw không count).
  /// - **CDN cache 300s** thay vì 60s → nhanh hơn cho user.
  /// - **Đơn giản hơn**: không cần Accept header đặc biệt.
  private static let lexiconUpdateEndpoint =
    "https://raw.githubusercontent.com/tuanlongsav/vkey/main/lexicon-update.json"

  /// L2: kích thước tối đa của gói từ điển tải về (defense-in-depth chống
  /// endpoint bị chiếm trả body khổng lồ → OOM). ~25 MB dư cho hàng chục nghìn entry.
  private static let maxLexiconPackageBytes = 25 * 1024 * 1024

  /// L1: Ed25519 public key (base64) để verify gói ĐÃ KÝ. RỖNG = tắt verify
  /// (hành vi hiện tại, không phá kênh update đang chạy). Xem hướng dẫn bật ở
  /// `LexiconSignatureVerifier`.
  private static let lexiconPublicKeyBase64 = ""

  /// Giãn nhịp trong RAM khi tải thất bại (mất mạng / lỗi máy chủ): 15 phút, không khoá 24h.
  private static let failedRetryCooldown: TimeInterval = 900

  let updatePackageURL: URL

  private let downloadLock = NSLock()
  private var inFlightDictionaryTask: URLSessionDataTask?
  private var lastFailedCheckDate: Date?

  init(updatePackageURL: URL?) {
    if let updatePackageURL {
      self.updatePackageURL = updatePackageURL
    } else {
      let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      let dir = appSupport?.appendingPathComponent("vkey/lexicon", isDirectory: true)
        ?? URL(fileURLWithPath: "/tmp")
      try? Self.ensureDirectory(dir)
      self.updatePackageURL = dir.appendingPathComponent("lexicon-update.json")
    }
  }

  static func ensureDirectory(_ url: URL) throws {
    try FileManager.default.createDirectory(
      at: url,
      withIntermediateDirectories: true,
      attributes: nil
    )
  }

  func writePackageData(_ data: Data) throws {
    try Self.ensureDirectory(updatePackageURL.deletingLastPathComponent())
    try data.write(to: updatePackageURL, options: .atomic)
  }

  func loadSavedPackage() -> LexiconUpdatePackage? {
    // File đã lưu KHÔNG được tin mù: mọi lần load đều phải qua cùng cổng kiểm tra
    // (size + cấu trúc + chữ ký) như đường tải mạng. Nếu không, ai ghi được file
    // này (vd vị trí world-writable, hoặc gói cũ chưa ký sau khi bật L1) sẽ bypass
    // hoàn toàn L1/L4. Gói không đạt → trả nil → reload rơi về lexicon embedded.
    guard FileManager.default.fileExists(atPath: updatePackageURL.path),
          let data = try? Data(contentsOf: updatePackageURL)
    else { return nil }
    return validatedPackage(data)
  }

  /// Cổng kiểm tra an toàn CHUNG cho 1 gói từ điển — dùng cho CẢ đường tải mạng
  /// và đường load file đã lưu: cap kích thước (L2), decode, giới hạn cấu trúc
  /// (L4), và verify chữ ký khi đã cấu hình key (L1). Trả `nil` nếu gói không đạt.
  func validatedPackage(_ data: Data) -> LexiconUpdatePackage? {
    guard data.count <= Self.maxLexiconPackageBytes,
          let package = try? JSONDecoder().decode(LexiconUpdatePackage.self, from: data),
          (try? package.validated()) != nil,
          LexiconSignatureVerifier.verify(package: package, publicKeyBase64: Self.lexiconPublicKeyBase64)
    else { return nil }
    return package
  }

  /// Như `validatedPackage` nhưng thêm early-reject theo `Content-Length` để khỏi
  /// buffer nguyên body khổng lồ (chỉ đường tải mạng mới có header này).
  private func validatedDownloadedPackage(
    _ data: Data, expectedContentLength: Int64
  ) -> LexiconUpdatePackage? {
    if expectedContentLength > Int64(Self.maxLexiconPackageBytes) { return nil }
    return validatedPackage(data)
  }

  func cancelInFlightDownloads() {
    downloadLock.lock()
    let task = inFlightDictionaryTask
    inFlightDictionaryTask = nil
    downloadLock.unlock()
    task?.cancel()
  }

  private func clearInFlightTask(_ task: URLSessionDataTask?) {
    downloadLock.lock()
    if inFlightDictionaryTask === task {
      inFlightDictionaryTask = nil
    }
    downloadLock.unlock()
  }

  private func recordFailedCheck(_ date: Date = Date()) {
    downloadLock.lock()
    lastFailedCheckDate = date
    downloadLock.unlock()
  }

  /// Auto-check & auto-apply dictionary update from GitHub.
  /// - Auto-throttled to once per 24h sau lần kiểm THÀNH CÔNG (unless `force = true`).
  /// - Lỗi mạng chỉ giãn nhịp 15 phút trong phiên để máy mở lúc offline không bị kẹt 24h.
  /// - Khi `force = true`: huỷ task cũ đang chạy (nếu có) trước khi mở yêu cầu mới.
  /// - Chỉ ghi `lastDictionaryCheckDate` sau khi xác thực (và lưu đĩa thành công nếu có bản mới).
  func checkForUpdate(
    force: Bool = false,
    currentVersion: @escaping () -> Int,
    onNewPackageData: @escaping (Data) throws -> Void
  ) {
    let now = Date()
    if !force {
      if let lastCheck = Defaults[.lastDictionaryCheckDate],
         now.timeIntervalSince(lastCheck) < 86400 {
        return
      }
      downloadLock.lock()
      let recentlyFailed = lastFailedCheckDate.map { now.timeIntervalSince($0) < Self.failedRetryCooldown } ?? false
      let alreadyInFlight = inFlightDictionaryTask != nil
      downloadLock.unlock()
      if recentlyFailed || alreadyInFlight {
        return
      }
    }

    guard let url = URL(string: Self.lexiconUpdateEndpoint) else {
      return
    }
    var request = URLRequest(url: url)
    request.cachePolicy = .reloadIgnoringLocalCacheData
    // 1.6.2+: raw.githubusercontent.com trả text/plain trực tiếp, không cần
    // Accept header tùy chỉnh.

    var taskRef: URLSessionDataTask?
    let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
      defer { self?.clearInFlightTask(taskRef) }
      guard let self = self,
            error == nil,
            let httpResponse = response as? HTTPURLResponse,
            httpResponse.statusCode == 200,
            let data = data else {
        if (error as? URLError)?.code != .cancelled {
          self?.recordFailedCheck()
        }
        return
      }

      guard let package = self.validatedDownloadedPackage(
              data, expectedContentLength: httpResponse.expectedContentLength)
      else {
        self.recordFailedCheck()
        return
      }
      if package.version > currentVersion() {
        do {
          try onNewPackageData(data)
        } catch {
          self.recordFailedCheck()
          return
        }
      }
      Defaults[.lastDictionaryCheckDate] = Date()
    }
    taskRef = task
    downloadLock.lock()
    let previousTask = force ? inFlightDictionaryTask : nil
    inFlightDictionaryTask = task
    downloadLock.unlock()
    previousTask?.cancel()
    task.resume()
  }
}
