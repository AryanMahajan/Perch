import AppKit
import Observation

/// Handles the volume and brightness keys and shows the level in the notch instead of the macOS pop-up.
///
/// Off until turned on, because catching those keys needs Accessibility permission. Any key Perch can't
/// act on is passed to macOS untouched.
@Observable
final class LevelsController {
    struct Level: Equatable {
        enum Kind { case volume, brightness }
        var kind: Kind
        var value: Float
        var isMuted = false
    }

    private enum Key: Int { case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7 }

    private(set) var isEnabled = false
    /// Set for a moment after a key press.
    private(set) var current: Level?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var tap: CFMachPort?
    @ObservationIgnored private var tapSource: CFRunLoopSource?
    @ObservationIgnored private var hiding: Task<Void, Never>?
    @ObservationIgnored private var waitingForPermission: Task<Void, Never>?
    /// Keys whose press Perch handled, so their release is swallowed too.
    @ObservationIgnored private var heldKeys: Set<Int> = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.bool(forKey: "levelsInNotch") { enable(prompting: false) }
    }

    func toggle() {
        if isEnabled {
            defaults.set(false, forKey: "levelsInNotch")
            isEnabled = false
            waitingForPermission?.cancel()
            removeTap()
        } else {
            defaults.set(true, forKey: "levelsInNotch")
            enable(prompting: true)
        }
    }

    private func enable(prompting: Bool) {
        isEnabled = true
        if AXIsProcessTrusted() {
            installTap()
            return
        }
        if prompting { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
        // macOS doesn't say when permission is granted, so check for a few minutes.
        waitingForPermission = Task { [weak self] in
            for _ in 0..<150 {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                if AXIsProcessTrusted() {
                    self?.installTap()
                    return
                }
            }
        }
    }

    // MARK: Keys

    private func installTap() {
        guard tap == nil else { return }
        let systemDefined = CGEventMask(1) << 14
        let callback: CGEventTapCallBack = { _, type, event, info in
            guard let info else { return Unmanaged.passUnretained(event) }
            let controller = Unmanaged<LevelsController>.fromOpaque(info).takeUnretainedValue()
            // The tap runs on the main run loop.
            nonisolated(unsafe) let event = event
            let isHandled = MainActor.assumeIsolated { controller.handle(type, event) }
            return isHandled ? nil : Unmanaged.passUnretained(event)
        }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: systemDefined, callback: callback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = port
        tapSource = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
    }

    private func removeTap() {
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        tapSource = nil
        heldKeys = []
    }

    /// True if Perch acted on the key and macOS shouldn't see it.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard type.rawValue == 14, let event = NSEvent(cgEvent: event), event.subtype.rawValue == 8 else { return false }
        let code = (event.data1 & 0xFFFF_0000) >> 16
        guard let key = Key(rawValue: code) else { return false }
        guard (event.data1 & 0xFF00) >> 8 == 0xA else { return heldKeys.remove(code) != nil }

        let modifiers = event.modifierFlags.intersection([.option, .shift, .control, .command])
        let isFine = modifiers == [.option, .shift]
        // Option on its own opens System Settings, for example. Leave those to macOS.
        guard modifiers.isEmpty || isFine, press(key, isFine: isFine) else { return false }
        heldKeys.insert(code)
        return true
    }

    private func press(_ key: Key, isFine: Bool) -> Bool {
        switch key {
        case .soundUp, .soundDown:
            guard let volume = AudioOutput.volume else { return false }
            let new = Self.step(volume, up: key == .soundUp, isFine: isFine)
            guard AudioOutput.setVolume(new) else { return false }
            if AudioOutput.isMuted != nil { _ = AudioOutput.setMuted(new == 0) }
            show(Level(kind: .volume, value: new, isMuted: new == 0))
        case .mute:
            guard let isMuted = AudioOutput.isMuted, AudioOutput.setMuted(!isMuted) else { return false }
            show(Level(kind: .volume, value: AudioOutput.volume ?? 0, isMuted: !isMuted))
        case .brightnessUp, .brightnessDown:
            guard let brightness = BuiltInDisplay.brightness else { return false }
            let new = Self.step(brightness, up: key == .brightnessUp, isFine: isFine)
            guard BuiltInDisplay.setBrightness(new) else { return false }
            show(Level(kind: .brightness, value: new))
        }
        return true
    }

    /// Moves to the next of macOS's 16 steps, or 64 finer ones.
    static func step(_ value: Float, up: Bool, isFine: Bool) -> Float {
        let steps: Float = isFine ? 64 : 16
        let position = value * steps
        // The small tolerance keeps rounding errors from turning one press into no change.
        let next = up ? (position + 0.01).rounded(.down) + 1 : (position - 0.01).rounded(.up) - 1
        return min(max(next / steps, 0), 1)
    }

    func show(_ level: Level) {
        current = level
        hiding?.cancel()
        hiding = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { self?.current = nil }
        }
    }
}
