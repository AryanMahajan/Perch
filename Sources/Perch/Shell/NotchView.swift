import SwiftUI

struct NotchView: View {
    let state: NotchState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var expanded: Bool { state.isExpanded }
    private var topRadius: CGFloat { expanded ? 14 : 6 }
    private var size: CGSize { expanded ? state.selected.size : state.closedSize }
    private var visible: Bool { expanded || state.isLive }

    private var animation: Animation {
        if reduceMotion { return .easeOut(duration: 0.15) }
        return expanded ? .spring(duration: 0.28, bounce: 0.18) : .spring(duration: 0.22, bounce: 0)
    }

    var body: some View {
        ZStack(alignment: .top) {
            background
                // Invisible while closed. On closing, it fades only once it has shrunk back to the notch.
                .animation(visible ? .linear(duration: 0.05) : .linear(duration: 0.08).delay(0.16)) {
                    $0.opacity(visible ? 1 : 0)
                }
            if expanded {
                panelContent
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
            } else if state.isLive {
                FocusLiveView(timer: state.timer, notchWidth: state.notchSize.width)
                    .frame(height: state.notchSize.height)
                    .transition(.opacity)
            }
        }
        // The concave corners extend outside the body on each side.
        .frame(width: size.width + topRadius * 2, height: size.height, alignment: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(animation, value: expanded)
        .animation(animation, value: state.selected.id)
        .animation(animation, value: state.isLive)
        .environment(\.colorScheme, .dark)
    }

    /// Glass panel. Black behind the header, to merge with the camera housing, then clearing towards
    /// the bottom. Some black stays throughout so white text is readable over bright windows.
    private var background: some View {
        let shape = NotchShape(topRadius: topRadius, bottomRadius: expanded ? 28 : 10)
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
            HStack(spacing: Self.tabSpacing) {
                ForEach(state.modules) { tabButton($0) }
            }
            .background(alignment: .leading) {
                // One highlight that slides between tabs.
                Capsule()
                    .fill(.white.opacity(0.18))
                    .frame(width: Self.tabSize.width, height: Self.tabSize.height)
                    .offset(x: CGFloat(selectedIndex) * (Self.tabSize.width + Self.tabSpacing))
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 8)
            Color.clear.frame(width: state.notchSize.width)
            Color.clear.frame(maxWidth: .infinity).padding(.leading, 8)
        }
        .frame(height: state.notchSize.height)
    }

    private static let tabSize = CGSize(width: 34, height: 22)
    private static let tabSpacing: CGFloat = 2
    private var selectedIndex: Int { state.modules.firstIndex { $0.id == state.selected.id } ?? 0 }

    private func tabButton(_ module: PerchModule) -> some View {
        let isSelected = module.id == state.selected.id
        return Button {
            state.selected = module
        } label: {
            Image(systemName: module.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(isSelected ? 1 : 0.55))
                .frame(width: Self.tabSize.width, height: Self.tabSize.height)
                .contentShape(.capsule)
        }
        .buttonStyle(.pressable)
        .help(module.title)
        .accessibilityLabel(module.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
