import SwiftUI

/// The accent-filled button: "保存" and "戻す".
struct AccentButtonStyle: ButtonStyle {
    var height: CGFloat
    var horizontalPadding: CGFloat

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? Palette.onAccent.ui : Palette.textFaint.ui)
            .padding(.horizontal, horizontalPadding)
            .frame(height: height)
            .background(
                isEnabled ? Palette.accent.ui : Palette.disabledFill.ui,
                in: RoundedRectangle(cornerRadius: 7)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Rectangle())
    }
}

/// A button with no surface until it is hovered or active.
struct QuietButtonStyle: ButtonStyle {
    var isActive = false

    func makeBody(configuration: Configuration) -> some View {
        Surface(isActive: isActive || configuration.isPressed) { configuration.label }
    }

    private struct Surface<Label: View>: View {
        let isActive: Bool
        @ViewBuilder let label: Label

        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovering = false

        private var fill: Color {
            if isActive { return Palette.pressed.ui }
            return isHovering && isEnabled ? Palette.selection.ui : .clear
        }

        var body: some View {
            label
                .background(fill, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
                .onHover { isHovering = $0 }
        }
    }
}

/// A switch whose "on" is the app's accent, not the system's.
struct AccentToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.15)) { configuration.isOn.toggle() }
        } label: {
            Capsule()
                .fill(configuration.isOn ? Palette.accent.ui : Palette.toggleOff.ui)
                .frame(width: 38, height: 22)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle()
                        .fill(Palette.toggleKnob.ui)
                        .shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                        .padding(2)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// One-pixel-high rule in the app's separator colour.
struct Hairline: View {
    var body: some View {
        Palette.separator.ui.frame(height: 1)
    }
}
