import SwiftUI

/// Plain button that brightens under the pointer and shrinks slightly while pressed.
struct PressableButtonStyle: ButtonStyle {
    /// For small text buttons, which are dimmed until pointed at.
    var isQuiet = false

    func makeBody(configuration: Configuration) -> some View {
        PressableLabel(configuration: configuration, isQuiet: isQuiet)
    }
}

private struct PressableLabel: View {
    let configuration: ButtonStyleConfiguration
    let isQuiet: Bool
    @Environment(\.isEnabled) private var isEnabled
    // Spelled out because the @State macro plugin only ships with full Xcode, not the Command Line Tools.
    private let isHovered = State(initialValue: false)

    init(configuration: ButtonStyleConfiguration, isQuiet: Bool) {
        self.configuration = configuration
        self.isQuiet = isQuiet
    }

    private var isLit: Bool { isHovered.wrappedValue && isEnabled }

    var body: some View {
        configuration.label
            .brightness(isLit && !isQuiet ? 0.12 : 0)
            .opacity(!isEnabled ? 0.4 : isQuiet && !isLit ? 0.65 : 1)
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.3), value: configuration.isPressed)
            .animation(.smooth(duration: 0.2), value: isEnabled)
            .animation(.easeOut(duration: 0.15), value: isLit)
            .onHover { isHovered.wrappedValue = $0 }
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
    static var quiet: PressableButtonStyle { PressableButtonStyle(isQuiet: true) }
}
