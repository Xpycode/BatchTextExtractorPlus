import SwiftUI

public struct FCPToolbarButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .regular))
            .foregroundStyle(configuration.isPressed ? Theme.textMuted : Theme.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(configuration.isPressed ? Theme.panelBackground : .clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}
