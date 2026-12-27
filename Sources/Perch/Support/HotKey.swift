import Carbon.HIToolbox
import Foundation

/// The key combination that opens Perch from anywhere. Needs no permission, and Perch can't see any other keys.
final class HotKey {
    enum Choice: String, CaseIterable {
        case controlOptionP, controlOptionSpace, optionShiftP, off

        var title: String {
            switch self {
            case .controlOptionP: "⌃⌥P"
            case .controlOptionSpace: "⌃⌥Space"
            case .optionShiftP: "⌥⇧P"
            case .off: "Off"
            }
        }

        fileprivate var keys: (code: Int, modifiers: Int)? {
            switch self {
            case .controlOptionP: (kVK_ANSI_P, controlKey | optionKey)
            case .controlOptionSpace: (kVK_Space, controlKey | optionKey)
            case .optionShiftP: (kVK_ANSI_P, optionKey | shiftKey)
            case .off: nil
            }
        }
    }

    private(set) var choice: Choice
    var onPress: () -> Void = {}

    private let defaults: UserDefaults
    private var reference: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        choice = defaults.string(forKey: "openShortcut").flatMap(Choice.init) ?? .controlOptionP
    }

    func start() {
        if handler == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            // This object lives as long as the app, so the unretained pointer stays valid.
            InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let address = UInt(bitPattern: context)
                MainActor.assumeIsolated {
                    guard let pointer = UnsafeRawPointer(bitPattern: address) else { return }
                    Unmanaged<HotKey>.fromOpaque(pointer).takeUnretainedValue().onPress()
                }
                return noErr
            }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        register()
    }

    func choose(_ choice: Choice) {
        self.choice = choice
        defaults.set(choice.rawValue, forKey: "openShortcut")
        register()
    }

    private func register() {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
        guard let keys = choice.keys else { return }
        let id = EventHotKeyID(signature: 0x5052_4348, id: 1) // "PRCH"
        let status = RegisterEventHotKey(UInt32(keys.code), UInt32(keys.modifiers), id, GetApplicationEventTarget(), 0, &reference)
        if status != noErr { NSLog("Perch couldn't register its shortcut: %d", status) }
    }
}
