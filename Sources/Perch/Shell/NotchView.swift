import SwiftUI

struct NotchView: View {
    let state: NotchState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let closeDuration = 0.34

    private var expanded: Bool { state.isExpanded }
    private var topRadius: CGFloat { expanded ? 14 : 6 }
    private var size: CGSize { expanded ? state.selected.size : state.closedSize }
    /// The concave corners extend outside the body on each side.
    private var outerSize: CGSize { CGSize(width: size.width + topRadius * 2, height: size.height) }
    private var shape: NotchShape { NotchShape(topRadius: topRadius, bottomRadius: expanded ? 28 : 10) }
    private var visible: Bool { expanded || state.live != .none }

    private var animation: Animation {
        if reduceMotion { return .easeOut(duration: 0.15) }
        // Closing uses a curve, not a spring: a spring does most of the shrinking at once, then creeps to a stop.
        return expanded ? .spring(duration: 0.36, bounce: 0.1) : .timingCurve(0.4, 0, 0.25, 1, duration: Self.closeDuration)
    }

    var body: some View {
        ZStack(alignment: .top) {
            background
                // Invisible while closed. On closing, it fades only once it has shrunk back to the notch.
                .animation(visible ? .linear(duration: 0.05) : .easeOut(duration: 0.1).delay(reduceMotion ? 0.05 : Self.closeDuration - 0.05)) {
                    $0.opacity(visible ? 1 : 0)
                }
            foreground
        }
        .frame(width: outerSize.width, height: outerSize.height, alignment: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(animation, value: expanded)
        .animation(animation, value: state.selected.id)
        .animation(animation, value: state.closedSize)
        .animation(animation, value: state.modules.map(\.id))
        .environment(\.colorScheme, .dark)
    }

    /// Clipped to the same moving shape as the background, so nothing is left outside it while closing.
    private var foreground: some View {
        ZStack(alignment: .top) {
            if expanded {
                panelContent
                    .transition(.asymmetric(
                        // Fades in just behind the panel, so it seems to come out of the notch.
                        insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.04))
                            .combined(with: .scale(scale: 0.94, anchor: .top)),
                        // Shrinks along with the panel, and is gone before the edges cut into it.
                        removal: .opacity.animation(.easeOut(duration: 0.15))
                            .combined(with: .scale(scale: reduceMotion ? 1 : 0.4, anchor: .top))
                    ))
            } else {
                liveContent
                    .frame(height: state.notchSize.height)
                    .transition(.opacity)
            }
        }
        .frame(width: outerSize.width, height: outerSize.height, alignment: .top)
        .clipShape(shape)
    }

    /// Glass panel. Black behind the header, to merge with the camera housing, then clearing towards
    /// the bottom. Some black stays throughout so white text is readable over bright windows.
    private var background: some View {
        let headerEnd = min(state.notchSize.height / state.selected.size.height, 0.3)
        return ZStack {
            // Kept as its own layer: content passed to glassEffect is drawn as part of the glass.
            Color.clear.glassEffect(expanded ? .regular : .identity, in: shape)
            shape.fill(LinearGradient(
                stops: [
                    .init(color: .black, location: headerEnd),
                    .init(color: .black.opacity(expanded ? 0.62 : 1), location: headerEnd + 0.3),
                    .init(color: .black.opacity(expanded ? 0.3 : 1), location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            ))
            // Light catching the lower edge.
            shape.stroke(LinearGradient(
                stops: [
                    .init(color: .clear, location: headerEnd),
                    .init(color: .white.opacity(expanded ? 0.28 : 0), location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            ), lineWidth: 1)
        }
    }

    @ViewBuilder private var liveContent: some View {
        switch state.live {
        case .none: EmptyView()
        case .level:
            if let level = state.model.levels.current { LevelLiveView(level: level, notchWidth: state.notchSize.width) }
        case .timer: FocusLiveView(timer: state.model.timer, notchWidth: state.notchSize.width)
        }
    }

    private var panelContent: some View {
        VStack(spacing: 0) {
            header
            // Overlaps the old and new tab while they cross-fade. A stack would push one below the other.
            ZStack {
                state.selected.content()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                    .id(state.selected.id)
                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace))
            }
        }
        .frame(width: state.selected.size.width, height: state.selected.size.height)
    }

    /// Tabs sit against the notch, so they don't move when the panel changes size.
    private var header: some View {
        HStack(spacing: 0) {
            tabs(state.modules.prefix(tabsOnLeft))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 8)
            Color.clear.frame(width: state.notchSize.width)
            tabs(state.modules.dropFirst(tabsOnLeft))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 8)
        }
        .frame(height: state.notchSize.height)
    }

    private static let tabSize = CGSize(width: 34, height: 22)
    private static let tabSpacing: CGFloat = 2
    private var tabsOnLeft: Int { (state.modules.count + 1) / 2 }

    private func tabs(_ modules: ArraySlice<PerchModule>) -> some View {
        let selected = modules.firstIndex { $0.id == state.selected.id }
        return HStack(spacing: Self.tabSpacing) {
            ForEach(modules) { tabButton($0) }
        }
        .background(alignment: .leading) {
            // One highlight that slides between the tabs on each side.
            Capsule()
                .fill(.white.opacity(selected == nil ? 0 : 0.18))
                .frame(width: Self.tabSize.width, height: Self.tabSize.height)
                .offset(x: CGFloat((selected ?? modules.startIndex) - modules.startIndex) * (Self.tabSize.width + Self.tabSpacing))
        }
    }

    private func tabButton(_ module: PerchModule) -> some View {
        let isSelected = module.id == state.selected.id
        return Button {
            state.select(module.id)
        } label: {
            Image(systemName: module.symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: Self.tabSize.width, height: Self.tabSize.height)
                .contentShape(.capsule)
        }
        .buttonStyle(PressableButtonStyle(isQuiet: !isSelected))
        .help(module.title)
        .accessibilityLabel(module.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .contextMenu {
            Button("Move Left") { state.model.tabs.move(module.id, by: -1, in: state.model.modules) }
                .disabled(module.id == state.modules.first?.id)
            Button("Move Right") { state.model.tabs.move(module.id, by: 1, in: state.model.modules) }
                .disabled(module.id == state.modules.last?.id)
            Divider()
            Button("Hide \(module.title)") { state.model.tabs.toggle(module.id, in: state.model.modules) }
                .disabled(state.modules.count < 2)
        }
    }
}
