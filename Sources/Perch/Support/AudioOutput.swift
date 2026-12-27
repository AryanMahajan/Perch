import AudioToolbox
import CoreAudio

/// The sound outputs, and the volume and mute of the current one. Nil where the device doesn't support it.
enum AudioOutput {
    struct Device: Identifiable, Equatable {
        let id: AudioDeviceID
        let name: String
        let transport: UInt32

        var symbol: String {
            let text = name.lowercased()
            if text.contains("airpods") { return "airpods" }
            if text.contains("headphone") || text.contains("headset") || text.contains("buds") { return "headphones" }
            return switch transport {
            case kAudioDeviceTransportTypeBuiltIn: "laptopcomputer"
            case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: text.contains("speaker") ? "hifispeaker.fill" : "headphones"
            case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: "display"
            case kAudioDeviceTransportTypeAirPlay: "airplay.audio"
            default: "hifispeaker.fill"
            }
        }
    }

    /// What macOS itself would offer in Sound settings, by name.
    static var devices: [Device] {
        var list = address(kAudioHardwarePropertyDevices, scope: kAudioObjectPropertyScopeGlobal)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return [] }
        // Fewer than announced if a device was unplugged in between.
        return ids.prefix(Int(size) / MemoryLayout<AudioDeviceID>.size).compactMap { id in
            let canBeDefault = number(kAudioDevicePropertyDeviceCanBeDefaultDevice, of: id, scope: kAudioDevicePropertyScopeOutput)
            let isHidden = number(kAudioDevicePropertyIsHidden, of: id, scope: kAudioObjectPropertyScopeGlobal)
            guard canBeDefault == 1, isHidden != 1, let name = name(of: id) else { return nil }
            return Device(id: id, name: name, transport: number(kAudioDevicePropertyTransportType, of: id, scope: kAudioObjectPropertyScopeGlobal) ?? 0)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static var currentID: AudioDeviceID? { device }

    static func select(_ id: AudioDeviceID) -> Bool {
        var address = address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        var id = id
        return AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil,
                                          UInt32(MemoryLayout<AudioDeviceID>.size), &id) == noErr
    }

    private static func number(_ selector: AudioObjectPropertySelector, of id: AudioDeviceID, scope: AudioObjectPropertyScope) -> UInt32? {
        var address = address(selector, scope: scope)
        var value = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func name(of id: AudioDeviceID) -> String? {
        var address = address(kAudioObjectPropertyName, scope: kAudioObjectPropertyScopeGlobal)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    static var isMuted: Bool? { read(kAudioDevicePropertyMute, as: UInt32(0)).map { $0 != 0 } }

    static func setMuted(_ muted: Bool) -> Bool { write(kAudioDevicePropertyMute, UInt32(muted ? 1 : 0)) }

    static var volume: Float? { read(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, as: Float32(0)) }

    static func setVolume(_ volume: Float) -> Bool {
        write(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, Float32(min(max(volume, 0), 1)))
    }

    private static var device: AudioDeviceID? {
        var address = address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    /// Only reads properties that can also be changed, since the controls are useless otherwise.
    private static func read<Value: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, as initial: Value) -> Value? {
        guard let device else { return nil }
        var address = address(selector)
        var settable = DarwinBoolean(false)
        guard AudioObjectHasProperty(device, &address),
              AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return nil }
        var value = initial
        var size = UInt32(MemoryLayout<Value>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func write<Value: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, _ value: Value) -> Bool {
        guard let device else { return false }
        var address = address(selector)
        var value = value
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Value>.size), &value) == noErr
    }
}
