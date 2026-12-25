import SwiftUI

struct LevelLiveView: View {
    static let sideWidth: CGFloat = 96

    let level: LevelsController.Level
    let notchWidth: CGFloat

    private var symbol: String {
        if level.kind == .brightness { return "sun.max.fill" }
        if level.isMuted { return "speaker.slash.fill" }
        return level.value < 0.34 ? "speaker.wave.1.fill" : level.value < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: symbol).contentTransition(.symbolEffect(.replace)).frame(width: 20)
                Text("\(Int((level.isMuted ? 0 : level.value * 100).rounded()))%")
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .padding(.leading, 12)
            .frame(width: Self.sideWidth, alignment: .leading)
            Color.clear.frame(width: notchWidth)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(.white).frame(width: 70 * CGFloat(level.isMuted ? 0 : level.value))
            }
            .frame(width: 70, height: 5)
            .frame(width: Self.sideWidth)
        }
        .font(.system(size: 12, weight: .semibold, design: .rounded))
        .animation(.smooth(duration: 0.18), value: level)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(level.kind == .volume ? "Volume" : "Brightness")
        .accessibilityValue("\(Int((level.value * 100).rounded())) percent")
    }
}
