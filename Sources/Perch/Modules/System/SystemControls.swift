import AppKit
import IOKit.pwr_mgt
import Observation

/// Quick actions. Lives as long as the app, so keep awake stays on after the panel closes.
@Observable
final class SystemControls {
    private(set) var isKeepingAwake = false
    private(set) var isDarkMode = false
    /// Nil when the current output (some HDMI displays, for example) can't be muted.
    private(set) var isMuted: Bool?
    /// Nil when the output or screen has no level Perch can change.
    private(set) var volume: Float?
    private(set) var brightness: Float?
    private(set) var outputs: [AudioOutput.Device] = []
    private(set) var outputID: AudioOutput.Device.ID?
    private(set) var message: String?

    @ObservationIgnored private var awakeAssertion = IOPMAssertionID(0)

    // Read once up front so nothing looks unavailable for a moment when the tab first opens.
    init() { refresh() }

    func refresh() {
        isDarkMode = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleInterfaceStyle"] as? String == "Dark"
        isMuted = AudioOutput.isMuted
        volume = AudioOutput.volume
        brightness = BuiltInDisplay.brightness
        // Setting an equal value would still redraw the tab, and close its menu.
        let devices = AudioOutput.devices
        if devices != outputs { outputs = devices }
        if outputID != AudioOutput.currentID { outputID = AudioOutput.currentID }
    }

    // MARK: Sound output

    var output: AudioOutput.Device? { outputs.first { $0.id == outputID } }

    func selectOutput(_ device: AudioOutput.Device) {
        message = AudioOutput.select(device.id) ? nil : "Couldn't switch to \(device.name)."
        // Each output has its own volume and mute.
        refresh()
    }

    func clearMessage() { message = nil }

    // MARK: Keep awake

    /// macOS drops the assertion by itself if Perch quits.
    func toggleKeepAwake() {
        if isKeepingAwake {
            IOPMAssertionRelease(awakeAssertion)
            isKeepingAwake = false
        } else {
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Perch: Keep Awake" as CFString,
                &awakeAssertion
            )
            isKeepingAwake = result == kIOReturnSuccess
            message = isKeepingAwake ? nil : "Couldn't keep the Mac awake."
        }
    }

    // MARK: Dark mode

    /// Goes through System Events, so macOS asks for Automation permission the first time.
    func toggleDarkMode() async {
        let target = !isDarkMode
        let script = "tell application \"System Events\" to tell appearance preferences to set dark mode to \(target)"
        if case .success = await AppleScriptRunner.run(script) {
            isDarkMode = target
            message = nil
        } else {
            message = "Allow Perch in System Settings → Privacy & Security → Automation."
        }
    }

    // MARK: Volume and brightness

    func changeVolume(to value: Float) {
        guard AudioOutput.setVolume(value) else { return }
        volume = value
        // The same as the volume keys: silent at zero, and moving it brings the sound back.
        if let isMuted, isMuted != (value == 0), AudioOutput.setMuted(value == 0) { self.isMuted = value == 0 }
    }

    func changeBrightness(to value: Float) {
        if BuiltInDisplay.setBrightness(value) { brightness = value }
    }

    // MARK: Mute

    func toggleMute() {
        guard let muted = AudioOutput.isMuted else { return }
        message = AudioOutput.setMuted(!muted) ? nil : "Couldn't change mute on this output."
        isMuted = AudioOutput.isMuted
    }

    // MARK: Lock screen

    /// There is no public API for this. If Apple removes the private function, the button is disabled.
    private static let lockFunction: (@convention(c) () -> Int32)? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
              let symbol = dlsym(library, "SACLockScreenImmediate") else { return nil }
        return unsafeBitCast(symbol, to: (@convention(c) () -> Int32).self)
    }()

    var canLock: Bool { Self.lockFunction != nil }

    func lockScreen() { _ = Self.lockFunction?() }
}
