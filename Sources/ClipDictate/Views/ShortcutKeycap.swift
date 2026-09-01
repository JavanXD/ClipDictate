import SwiftUI

/// Keyboard-key visual for the current push-to-talk shortcut.
struct ShortcutKeycap: View {
    let label: String
    var minWidth: CGFloat = 88

    var body: some View {
        Text(label)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(minWidth: minWidth)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Color.primary.opacity(0.14), lineWidth: 1)
            )
            .accessibilityLabel(label)
    }
}
