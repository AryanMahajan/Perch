import Foundation
import IOKit.ps
import Observation

/// CPU, memory, disk and battery readings. Samples only while `run()` is active.
@Observable
final class SystemStats {
    struct Usage: Equatable {
        var used: Double
        var total: Double
        var fraction: Double { total > 0 ? min(max(used / total, 0), 1) : 0 }
    }

    struct Battery: Equatable {
        var fraction: Double
        var isCharging: Bool
        var isPluggedIn: Bool
    }

    private(set) var cpu: Double?
    private(set) var memory: Usage?
    private(set) var disk: Usage?
    private(set) var battery: Battery?

    @ObservationIgnored private let host = mach_host_self()
    @ObservationIgnored private var lastTicks: (busy: UInt32, idle: UInt32)?

    func run() async {
        lastTicks = nil
        disk = Self.readDisk()
        sample()
        // CPU use is the change between two readings, so take the second one soon.
        try? await Task.sleep(for: .milliseconds(300))
        while !Task.isCancelled {
            sample()
            try? await Task.sleep(for: .seconds(2))
        }
    }

    private func sample() {
        if let value = readCPU() { cpu = value }
        memory = readMemory()
        battery = Self.readBattery()
    }

    private func readCPU() -> Double? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        // Order: user, system, idle, nice. Counters wrap, hence the wrapping arithmetic.
        let ticks = info.cpu_ticks
        let now = (busy: ticks.0 &+ ticks.1 &+ ticks.3, idle: ticks.2)
        defer { lastTicks = now }
        guard let last = lastTicks else { return nil }
        let busy = Double(now.busy &- last.busy)
        let idle = Double(now.idle &- last.idle)
        return busy + idle > 0 ? busy / (busy + idle) : nil
    }

    /// App memory + wired + compressed, which is how Activity Monitor defines "Memory Used".
    private func readMemory() -> Usage? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let app = Double(info.internal_page_count) - Double(info.purgeable_count)
        let pages = app + Double(info.wire_count) + Double(info.compressor_page_count)
        return Usage(used: pages * Double(getpagesize()), total: Double(ProcessInfo.processInfo.physicalMemory))
    }

    private static func readDisk() -> Usage? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let free = values.volumeAvailableCapacityForImportantUsage else { return nil }
        return Usage(used: Double(total) - Double(free), total: Double(total))
    }

    /// Nil on Macs without a battery.
    private static func readBattery() -> Battery? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let info = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  info[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = info[kIOPSCurrentCapacityKey] as? Int,
                  let max = info[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return Battery(
                fraction: Double(current) / Double(max),
                isCharging: info[kIOPSIsChargingKey] as? Bool ?? false,
                isPluggedIn: info[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            )
        }
        return nil
    }
}
