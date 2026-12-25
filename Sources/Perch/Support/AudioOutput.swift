import AudioToolbox
import CoreAudio

/// Volume and mute of the current sound output. Nil where the device doesn't support it.
enum AudioOutput {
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
