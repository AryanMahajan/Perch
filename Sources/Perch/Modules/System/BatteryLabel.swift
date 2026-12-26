import SwiftUI

/// Small battery level for Home. Shows nothing on Macs without a battery.
struct BatteryLabel: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            if let battery = SystemStats.readBattery() {
                HStack(spacing: 4) {
                    Image(systemName: symbol(battery)).foregroundStyle(tint(battery))
                    Text(battery.fraction, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.system(size: 12, weight: .medium))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Battery")
                .accessibilityValue("\(Int((battery.fraction * 100).rounded())) percent\(battery.isCharging ? ", charging" : "")")
            }
        }
    }

    private func symbol(_ battery: SystemStats.Battery) -> String {
        if battery.isPluggedIn { return "battery.100percent.bolt" }
        switch battery.fraction {
        case ..<0.13: return "battery.0percent"
        case ..<0.38: return "battery.25percent"
        case ..<0.63: return "battery.50percent"
        case ..<0.88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    private func tint(_ battery: SystemStats.Battery) -> Color {
        if battery.isPluggedIn { return .green }
        return battery.fraction <= 0.2 ? .red : .white
    }
}
