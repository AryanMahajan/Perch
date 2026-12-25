import AppKit
import CoreAudio
import IOKit.pwr_mgt
import Observation

/// Quick actions. Lives as long as the app, so keep awake stays on after the panel closes.
@Observable
final class SystemControls {
    private(set) var isKeepingAwake = false
    private(set) var isDarkMode = false
    /// Nil when the current output (some HDMI displays, for example) can't be muted.
    private(set) var isMuted: Bool?
    private(set) var message: String?

    @ObservationIgnored private var awakeAssertion = IOPMAssertionID(0)

    func refresh() {
        isDarkMode = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleInterfaceStyle"] as? String == "Dark"
        isMuted = Self.readMute()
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
    /// A separate process keeps the notch responsive while that prompt is open.
    func toggleDarkMode() async {
        let target = !isDarkMode
        let script = "tell application \"System Events\" to tell appearance preferences to set dark mode to \(target)"
        if await Self.runAppleScript(script) {
            isDarkMode = target
            message = nil
        } else {
            message = "Allow Perch in System Settings → Privacy & Security → Automation."
        }
    }

    private static func runAppleScript(_ source: String) async -> Bool {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", source]
            process.standardError = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.terminationHandler = { @Sendable in continuation.resume(returning: $0.terminationStatus == 0) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(returning: false)
            }
        }
    }

    // MARK: Mute

    func toggleMute() {
        guard let muted = Self.readMute() else { return }
        message = Self.setMute(!muted) ? nil : "Couldn't change mute on this output."
        isMuted = Self.readMute()
    }

    private static var muteAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    private static func outputDevice() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    static func readMute() -> Bool? {
        guard let device = outputDevice() else { return nil }
        var address = muteAddress
        var settable = DarwinBoolean(false)
        guard AudioObjectHasProperty(device, &address),
              AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value != 0 : nil
    }

    static func setMute(_ muted: Bool) -> Bool {
        guard let device = outputDevice() else { return false }
        var address = muteAddress
        var value: UInt32 = muted ? 1 : 0
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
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
