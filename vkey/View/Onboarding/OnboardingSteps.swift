//
//  OnboardingSteps.swift
//  vkey
//
//  Thành phần dùng chung của 4 bước Onboarding (FeatureRow, TypingMethodCard); mỗi bước một tệp riêng.
//

import Cocoa
import Defaults
import SwiftUI
import VKeyCore

struct FeatureRow: View {
  let icon: String
  let text: String

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .frame(width: 32)
        .foregroundColor(VK.Color.brand)
      Text(text)
        .font(VK.Font.sans(13))
      Spacer()
    }
  }
}

struct TypingMethodCard: View {
  let method: TypingMethods
  let isSelected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text(method.rawValue)
            .font(VK.Font.sans(18, .semibold))
          Spacer()
          if isSelected {
            Image(systemName: "checkmark.circle.fill")
              .foregroundColor(VK.Color.brand)
          }
        }

        Text(method == .Telex ? "aa->â, aw->ă, as->á" : "a6->â, a8->ă, a1->á")
          .font(VK.Font.sans(18))
          .foregroundColor(VK.Color.fg2)
      }
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(isSelected ? VK.Color.brand.opacity(0.1) : VK.Color.subtleFill)
      .cornerRadius(8)
      .overlay(
        RoundedRectangle(cornerRadius: 8)
          .stroke(isSelected ? VK.Color.brand : Color.clear, lineWidth: 2)
      )
    }
    .buttonStyle(.plain)
  }
}
