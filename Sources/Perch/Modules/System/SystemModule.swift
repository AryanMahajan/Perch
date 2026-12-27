import SwiftUI

extension PerchModule {
    static let system: PerchModule = {
        let stats = SystemStats()
        let controls = SystemControls()
        return PerchModule(
            id: "system", title: "System", symbol: "gauge.with.dots.needle.50percent",
            size: CGSize(width: 540, height: 248)
        ) { AnyView(SystemView(stats: stats, controls: controls)) }
    }()
}

private struct SystemView: View {
    let stats: SystemStats
    let controls: SystemControls

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                gauge("CPU", stats.cpu, detail: "All cores", tint: loadTint(stats.cpu))
                gauge("Memory", stats.memory?.fraction, detail: usageText(stats.memory, style: .memory), tint: loadTint(stats.memory?.fraction))
                gauge("Disk", stats.disk?.fraction, detail: freeText(stats.disk), tint: loadTint(stats.disk?.fraction))
                if let battery = stats.battery {
                    gauge("Battery", battery.fraction, detail: batteryText(battery), tint: batteryTint(battery))
                }
            }
            HStack(spacing: 16) {
                HStack(spacing: 6) {
                    LevelSlider(title: "Volume", symbol: volumeSymbol, value: controls.isMuted == true ? 0 : controls.volume) { controls.changeVolume(to: $0) }
                    if !controls.outputs.isEmpty { outputMenu }
                }
                LevelSlider(title: "Brightness", symbol: "sun.max.fill", value: controls.brightness) { controls.changeBrightness(to: $0) }
            }
            if let message = controls.message {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .frame(height: 34)
                    .onTapGesture { controls.clearMessage() }
            } else {
                actions
            }
        }
        .padding(.top, 10)
        .task { await stats.run() }
        .task {
            // These can also change outside Perch. Waits first, so reading them doesn't interrupt the opening animation.
            try? await Task.sleep(for: .milliseconds(400))
            while !Task.isCancelled {
                controls.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onDisappear { controls.clearMessage() }
    }

    private var outputMenu: some View {
        Menu {
            Picker("Sound output", selection: Binding(
                get: { controls.outputID },
                set: { id in if let device = controls.outputs.first(where: { $0.id == id }) { controls.selectOutput(device) } }
            )) {
                ForEach(controls.outputs) { Label($0.name, systemImage: $0.symbol).tag(Optional($0.id)) }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: controls.output?.symbol ?? "hifispeaker.fill")
                .font(.system(size: 12, weight: .medium))
                .frame(width: 30, height: 24)
                .background(.white.opacity(0.13), in: .capsule)
                .contentShape(.capsule)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.pressable)
        .fixedSize()
        .help("Sound output: \(controls.output?.name ?? "unknown")")
        .accessibilityLabel("Sound output")
        .accessibilityValue(controls.output?.name ?? "unknown")
    }

    private var volumeSymbol: String {
        controls.isMuted == true || controls.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill"
    }

    private var actions: some View {
        HStack(spacing: 8) {
            ActionButton(title: "Awake", symbol: controls.isKeepingAwake ? "cup.and.saucer.fill" : "cup.and.saucer",
                         isOn: controls.isKeepingAwake) { controls.toggleKeepAwake() }
            ActionButton(title: "Dark", symbol: controls.isDarkMode ? "moon.fill" : "moon",
                         isOn: controls.isDarkMode) { Task { await controls.toggleDarkMode() } }
            ActionButton(title: "Mute", symbol: controls.isMuted == true ? "speaker.slash.fill" : "speaker.slash",
                         isOn: controls.isMuted == true) { controls.toggleMute() }
                .disabled(controls.isMuted == nil)
            ActionButton(title: "Lock", symbol: "lock", isOn: false) { controls.lockScreen() }
                .disabled(!controls.canLock)
        }
    }

    private func gauge(_ title: String, _ value: Double?, detail: String, tint: Color) -> some View {
        VStack(spacing: 5) {
            ZStack {
                Circle().stroke(.white.opacity(0.14), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: value ?? 0)
                    .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.4), value: value)
                Text(value.map { "\(Int(($0 * 100).rounded()))" } ?? "–")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.smooth(duration: 0.4), value: value)
            }
            .frame(width: 52, height: 52)
            VStack(spacing: 1) {
                Text(title).font(.system(size: 11, weight: .semibold))
                Text(detail).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value.map { "\(Int(($0 * 100).rounded())) percent" } ?? "unknown"), \(detail)")
    }

    private func loadTint(_ value: Double?) -> Color {
        switch value ?? 0 {
        case 0.9...: .red
        case 0.75...: .orange
        default: .white
        }
    }

    private func batteryTint(_ battery: SystemStats.Battery) -> Color {
        if battery.isPluggedIn { return .green }
        return battery.fraction <= 0.2 ? .red : .white
    }

    private func batteryText(_ battery: SystemStats.Battery) -> String {
        if battery.isCharging { return "Charging" }
        return battery.isPluggedIn ? "Plugged in" : "On battery"
    }

    private func usageText(_ usage: SystemStats.Usage?, style: ByteCountFormatStyle.Style) -> String {
        guard let usage else { return "–" }
        return "\(Self.size(Double(usage.used), style)) used"
    }

    private func freeText(_ usage: SystemStats.Usage?) -> String {
        guard let usage else { return "–" }
        return "\(Self.size(Double(usage.total - usage.used), .file)) free"
    }

    /// One decimal below 100, none above, such as 14.5 GB and 899 GB.
    private static func size(_ bytes: Double, _ style: ByteCountFormatStyle.Style) -> String {
        let gigabytes = bytes / (style == .memory ? 1_073_741_824 : 1_000_000_000)
        return "\(gigabytes.formatted(.number.precision(.fractionLength(gigabytes < 100 ? 1 : 0)))) GB"
    }
}

/// Drag or click anywhere along it. Dimmed when there's nothing to adjust.
private struct LevelSlider: View {
    let title: String
    let symbol: String
    let value: Float?
    let change: (Float) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 20)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18))
                    Capsule().fill(.white).frame(width: proxy.size.width * CGFloat(value ?? 0))
                }
                .frame(height: 8)
                .clipShape(.capsule)
                .frame(maxHeight: .infinity)
                // Taller than the bar looks, so it's easy to grab.
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { change(Float(min(max($0.location.x / proxy.size.width, 0), 1))) }
                )
            }
        }
        .frame(height: 24)
        .opacity(value == nil ? 0.35 : 1)
        .disabled(value == nil)
        .help(title)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value.map { "\(Int(($0 * 100).rounded())) percent" } ?? "unavailable")
        .accessibilityAdjustableAction { direction in
            guard let value else { return }
            change(min(max(value + (direction == .increment ? 0.0625 : -0.0625), 0), 1))
        }
    }
}

private struct ActionButton: View {
    let title: String
    let symbol: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isOn ? .black : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(.white.opacity(isOn ? 0.92 : 0.13), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.pressable)
        .animation(.smooth(duration: 0.2), value: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
