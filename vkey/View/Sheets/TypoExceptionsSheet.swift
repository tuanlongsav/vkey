//
//  TypoExceptionsSheet.swift
//  vkey — Danh sách chữ không tự sửa (đã ⌫ hoàn tác hai lần hoặc người dùng chọn "Không sửa nữa").
//

import Defaults
import SwiftUI

struct TypoExceptionsSheet: View {
  @Environment(\.dismiss) private var dismiss
  @Default(.typoCorrectionExceptions) private var exceptions

  var body: some View {
    VKSheetScaffold(
      title: "Chữ không tự sửa",
      subtitle: "Chuỗi phím bạn đã hai lần hoàn tác bằng ⌫ ngay sau khi tự sửa, hoặc đã chọn “Không sửa nữa”. vkey không tự sửa lại chúng.",
      width: 420,
      height: 480,
      headerExtra: {
        Text("\(exceptions.count) chữ")
          .font(.vk(.small))
          .foregroundStyle(VK.Color.fg2)
      }
    ) {
      if exceptions.isEmpty {
        VKEmptyState(
          systemImage: "checkmark.circle",
          title: "Chưa có chữ nào",
          message: "Khi vkey tự sửa sai, nhấn ⌫ ngay sau đó để trả lại chữ cũ; hoàn tác cùng chữ ấy lần thứ hai thì nó hiện ở đây.")
      } else {
        List {
          ForEach(exceptions.reversed(), id: \.self) { raw in
            HStack {
              Text(raw).font(.system(size: 13, design: .monospaced))
              Spacer()
              VKIconButton(
                systemName: "trash", label: "Bỏ \"\(raw)\" khỏi danh sách (tự sửa lại như thường)",
                tint: VK.Color.danger, size: 24
              ) {
                exceptions.removeAll { $0 == raw }
              }
            }
          }
        }
        .listStyle(.inset)
      }
    } footer: {
      if !exceptions.isEmpty {
        Button("Xoá hết") {
          exceptions = []
          Defaults[.typoUndoOnce] = []
        }
      }
      Spacer()
      Button("Đóng") { dismiss() }
        .keyboardShortcut(.cancelAction)
    }
  }
}
