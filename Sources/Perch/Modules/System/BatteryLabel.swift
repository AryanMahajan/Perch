import SwiftUI

/// Small battery levels for Home: the Mac, then connected Bluetooth accessories.
struct BatteryLabel: View {
    /// How many accessories fit. The tooltip lists them all.
    let accessoryLimit: Int
    // Spelled out because the @State macro plugin only ships with full Xcode, not the Command Line Tools.
    private let accessories = State<[AccessoryBattery]>(initialValue: [])

    init(accessoryLimit: Int) { self.accessoryLimit = accessoryLimit }

    var body: some View {
        HStack(spacing: 9) {
            mac
            ForEach(accessories.wrappedValue.prefix(accessoryLimit)) { accessory in
                HStack(spacing: 3) {
                    Image(systemName: accessory.symbol).foregroundStyle(accessory.fraction <= 0.2 ? .red : .white)
                    Text(accessory.fraction, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(accessory.name) battery")
                .accessibilityValue("\(Int((accessory.fraction * 100).rounded())) percent")
                .transition(.opacity)
            }
        }
        .font(.system(size: 12, weight: .medium))
        .lineLimit(1)
        .fixedSize()
        .help(accessories.wrappedValue.map { "\($0.name): \(Int(($0.fraction * 100).rounded()))%" }.joined(separator: "\n"))
        .animation(.smooth(duration: 0.25), value: accessories.wrappedValue)
        .task {
            // Waits for the panel to finish opening.
            try? await Task.sleep(for: .milliseconds(400))
            while !Task.isCancelled {
                let found = await AccessoryBattery.readAll()
                if !Task.isCancelled { accessories.wrappedValue = found }
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    /// Shows nothing on Macs without a battery.
    private var mac: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            if let battery = SystemStats.readBattery() {
                HStack(spacing: 4) {
                    Image(systemName: symbol(battery)).foregroundStyle(tint(battery))
                    Text(battery.fraction, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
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
