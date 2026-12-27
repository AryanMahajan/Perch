import Foundation
import IOKit

/// A connected Bluetooth accessory that shares its battery level with macOS. Many don't.
nonisolated struct AccessoryBattery: Identifiable, Equatable, Sendable {
    /// The Bluetooth address, or the name if there isn't one.
    let id: String
    let name: String
    let kind: String
    let fraction: Double

    var symbol: String {
        let text = (name + " " + kind).lowercased()
        if text.contains("airpods max") { return "airpods.max" }
        if text.contains("airpods pro") { return "airpods.pro" }
        if text.contains("airpods") { return "airpods" }
        if text.contains("head") || text.contains("buds") || text.contains("ear") { return "headphones" }
        if text.contains("trackpad") { return "rectangle.and.hand.point.up.left.fill" }
        if text.contains("mouse") { return "computermouse.fill" }
        if text.contains("keyboard") { return "keyboard.fill" }
        if text.contains("gamepad") || text.contains("controller") { return "gamecontroller.fill" }
        if text.contains("speaker") { return "hifispeaker.fill" }
        return "wave.3.right"
    }

    /// Reads both places macOS keeps these levels. Takes around a tenth of a second.
    @concurrent static func readAll() async -> [AccessoryBattery] {
        let listed = parse(profilerReport() ?? Data())
        let known = Set(listed.map(\.id))
        return listed + readInputDevices().filter { !known.contains($0.id) }
    }

    /// Headphones and others. There's no public function for this, so it asks the System Information tool.
    private static func profilerReport() -> Data? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json", "-timeout", "5"]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return data
    }

    static func parse(_ report: Data) -> [AccessoryBattery] {
        guard let root = try? JSONSerialization.jsonObject(with: report) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return [] }
        let connected = sections.flatMap { $0["device_connected"] as? [[String: Any]] ?? [] }
        return connected.flatMap { entry in
            entry.compactMap { name, value -> AccessoryBattery? in
                guard let details = value as? [String: Any] else { return nil }
                // Earbuds report each side. The lower one runs out first. The case doesn't count.
                let levels = details.compactMap { key, value -> Double? in
                    guard key.hasPrefix("device_batteryLevel"), !key.hasSuffix("Case"), let text = value as? String else { return nil }
                    return Double(text.trimmingCharacters(in: CharacterSet(charactersIn: "% ")))
                }
                guard let lowest = levels.min(), (0...100).contains(lowest) else { return nil }
                return AccessoryBattery(id: normalized(details["device_address"] as? String) ?? name, name: name,
                                        kind: details["device_minorType"] as? String ?? "", fraction: lowest / 100)
            }
        }
        .sorted { $0.name < $1.name }
    }

    /// Apple's mice, keyboards and trackpads.
    private static func readInputDevices() -> [AccessoryBattery] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDeviceManagementHIDEventService"), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var found: [AccessoryBattery] = []
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            func property(_ key: String) -> Any? { IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
            guard let percent = property("BatteryPercent") as? Int, (0...100).contains(percent), let name = property("Product") as? String else { continue }
            let id = normalized(property("DeviceAddress") as? String) ?? name
            if !found.contains(where: { $0.id == id }) {
                found.append(AccessoryBattery(id: id, name: name, kind: "", fraction: Double(percent) / 100))
            }
        }
        return found
    }

    private static func normalized(_ address: String?) -> String? {
        address?.uppercased().replacingOccurrences(of: "-", with: ":")
    }
}
