import Darwin
import Foundation
import IOKit
import IOKit.ps

public struct FanReading: Identifiable, Hashable, Sendable {
    public var id: Int
    public var name: String
    public var rpm: Int

    public init(id: Int, name: String, rpm: Int) {
        self.id = id
        self.name = name
        self.rpm = rpm
    }
}

public struct SystemSnapshot: Sendable {
    public var date: Date
    public var cpuUsage: Double
    public var cpuHistory: [Double]
    public var memoryUsed: Int64
    public var memoryTotal: Int64
    public var memoryPressure: String
    public var swapUsed: Int64
    public var diskUsed: Int64
    public var diskTotal: Int64
    public var diskFree: Int64
    public var diskName: String
    public var networkInBps: Double
    public var networkOutBps: Double
    public var networkHistory: [Double]
    public var fans: [FanReading]
    public var thermalState: String
    public var cpuTemperature: Double?
    public var batteryPercent: Int?
    public var batteryCharging: Bool
    public var powerSource: String
    public var uptime: TimeInterval
    public var loadAverage: Double
    public var processCount: Int

    public init(
        date: Date = Date(),
        cpuUsage: Double = 0,
        cpuHistory: [Double] = [],
        memoryUsed: Int64 = 0,
        memoryTotal: Int64 = 0,
        memoryPressure: String = "Normal",
        swapUsed: Int64 = 0,
        diskUsed: Int64 = 0,
        diskTotal: Int64 = 0,
        diskFree: Int64 = 0,
        diskName: String = "Macintosh HD",
        networkInBps: Double = 0,
        networkOutBps: Double = 0,
        networkHistory: [Double] = [],
        fans: [FanReading] = [],
        thermalState: String = "Nominal",
        cpuTemperature: Double? = nil,
        batteryPercent: Int? = nil,
        batteryCharging: Bool = false,
        powerSource: String = "Power Adapter",
        uptime: TimeInterval = 0,
        loadAverage: Double = 0,
        processCount: Int = 0
    ) {
        self.date = date
        self.cpuUsage = cpuUsage
        self.cpuHistory = cpuHistory
        self.memoryUsed = memoryUsed
        self.memoryTotal = memoryTotal
        self.memoryPressure = memoryPressure
        self.swapUsed = swapUsed
        self.diskUsed = diskUsed
        self.diskTotal = diskTotal
        self.diskFree = diskFree
        self.diskName = diskName
        self.networkInBps = networkInBps
        self.networkOutBps = networkOutBps
        self.networkHistory = networkHistory
        self.fans = fans
        self.thermalState = thermalState
        self.cpuTemperature = cpuTemperature
        self.batteryPercent = batteryPercent
        self.batteryCharging = batteryCharging
        self.powerSource = powerSource
        self.uptime = uptime
        self.loadAverage = loadAverage
        self.processCount = processCount
    }

    public var memoryRatio: Double {
        guard memoryTotal > 0 else { return 0 }
        return Double(memoryUsed) / Double(memoryTotal)
    }

    public var diskRatio: Double {
        guard diskTotal > 0 else { return 0 }
        return Double(diskUsed) / Double(diskTotal)
    }
}

public final class SystemMetricsSampler: @unchecked Sendable {
    private var previousCPU: host_cpu_load_info?
    private var previousNetwork: (inBytes: UInt64, outBytes: UInt64, date: Date)?
    private var cpuHistory: [Double] = []
    private var networkHistory: [Double] = []

    public init() {}

    public func sample() -> SystemSnapshot {
        let cpu = sampleCPU()
        cpuHistory.append(cpu)
        if cpuHistory.count > 40 { cpuHistory.removeFirst(cpuHistory.count - 40) }

        let memory = sampleMemory()
        let disk = sampleDisk()
        let network = sampleNetwork()
        networkHistory.append(network.inBps + network.outBps)
        if networkHistory.count > 40 { networkHistory.removeFirst(networkHistory.count - 40) }

        let battery = sampleBattery()
        return SystemSnapshot(
            cpuUsage: cpu,
            cpuHistory: cpuHistory,
            memoryUsed: memory.used,
            memoryTotal: memory.total,
            memoryPressure: memory.pressure,
            swapUsed: memory.swap,
            diskUsed: disk.used,
            diskTotal: disk.total,
            diskFree: disk.free,
            diskName: disk.name,
            networkInBps: network.inBps,
            networkOutBps: network.outBps,
            networkHistory: networkHistory,
            fans: sampleFans(),
            thermalState: thermalLabel(ProcessInfo.processInfo.thermalState),
            cpuTemperature: SMCReader.cpuTemperature(),
            batteryPercent: battery.percent,
            batteryCharging: battery.charging,
            powerSource: battery.source,
            uptime: ProcessInfo.processInfo.systemUptime,
            loadAverage: sampleLoad(),
            processCount: sampleProcessCount()
        )
    }

    private func sampleCPU() -> Double {
        var size = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        var info = host_cpu_load_info()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &size)
            }
        }
        guard result == KERN_SUCCESS else { return cpuHistory.last ?? 0 }
        defer { previousCPU = info }
        guard let previous = previousCPU else { return 0 }
        let user = Double(info.cpu_ticks.0 - previous.cpu_ticks.0)
        let system = Double(info.cpu_ticks.1 - previous.cpu_ticks.1)
        let idle = Double(info.cpu_ticks.2 - previous.cpu_ticks.2)
        let nice = Double(info.cpu_ticks.3 - previous.cpu_ticks.3)
        let total = user + system + idle + nice
        guard total > 0 else { return 0 }
        return min(max((user + system + nice) / total, 0), 1)
    }

    private func sampleMemory() -> (used: Int64, total: Int64, pressure: String, swap: Int64) {
        let total = Int64(ProcessInfo.processInfo.physicalMemory)
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.stride
        sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0)
        guard result == KERN_SUCCESS else {
            return (0, total, "Normal", Int64(swap.xsu_used))
        }
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let page = Int64(pageSize)
        let usedPages = Int64(stats.active_count + stats.wire_count + stats.compressor_page_count)
        let used = min(total, usedPages * page)
        let pressure: String
        if stats.compressor_page_count > stats.free_count * 2 {
            pressure = "High"
        } else if used > Int64(Double(total) * 0.85) {
            pressure = "Elevated"
        } else {
            pressure = "Normal"
        }
        return (used, total, pressure, Int64(swap.xsu_used))
    }

    private func sampleDisk() -> (used: Int64, total: Int64, free: Int64, name: String) {
        let volume = VolumeService.mountedVolumes().first { $0.path == "/" } ?? VolumeService.mountedVolumes().first
        guard let volume else { return (0, 0, 0, "Macintosh HD") }
        return (volume.usedBytes, volume.totalBytes, volume.availableBytes, volume.name)
    }

    private func sampleNetwork() -> (inBps: Double, outBps: Double) {
        var inBytes: UInt64 = 0
        var outBytes: UInt64 = 0
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return (0, 0) }
        defer { freeifaddrs(first) }
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let name = String(cString: current.pointee.ifa_name)
            if name != "lo0", let data = current.pointee.ifa_data {
                let stats = data.assumingMemoryBound(to: if_data.self).pointee
                inBytes += UInt64(stats.ifi_ibytes)
                outBytes += UInt64(stats.ifi_obytes)
            }
            pointer = current.pointee.ifa_next
        }
        let now = Date()
        defer { previousNetwork = (inBytes, outBytes, now) }
        guard let previous = previousNetwork else { return (0, 0) }
        let elapsed = now.timeIntervalSince(previous.date)
        guard elapsed > 0 else { return (0, 0) }
        let inDelta = inBytes >= previous.inBytes ? inBytes - previous.inBytes : 0
        let outDelta = outBytes >= previous.outBytes ? outBytes - previous.outBytes : 0
        return (Double(inDelta) / elapsed, Double(outDelta) / elapsed)
    }

    private func sampleBattery() -> (percent: Int?, charging: Bool, source: String) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef],
              let first = list.first,
              let info = IOPSGetPowerSourceDescription(blob, first)?.takeUnretainedValue() as? [String: Any] else {
            return (nil, false, "Power Adapter")
        }
        let percent = info[kIOPSCurrentCapacityKey] as? Int
        let charging = (info[kIOPSIsChargingKey] as? Bool) ?? false
        let source = (info[kIOPSPowerSourceStateKey] as? String) ?? "Power Adapter"
        return (percent, charging, source == kIOPSACPowerValue ? "Power Adapter" : "Battery")
    }

    private func sampleFans() -> [FanReading] {
        SMCReader.fans()
    }

    private func sampleLoad() -> Double {
        var loads = [Double](repeating: 0, count: 3)
        let count = getloadavg(&loads, 3)
        return count > 0 ? loads[0] : 0
    }

    private func sampleProcessCount() -> Int {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size = 0
        sysctl(&mib, 4, nil, &size, nil, 0)
        return size / MemoryLayout<kinfo_proc>.stride
    }

    private func thermalLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }
}

private enum SMCReader {
    static func cpuTemperature() -> Double? {
        let keys = [
            "Tp01", "Tp05", "Tp09", "Tp0D", "Tp0H", "Tp0L", "Tp0P", "Tp0X", "Tp0b", "Tp0j", "Tp0n",
            "TC0P", "TC0D", "TC0E", "TC0F", "TC0c", "TC1c", "TC2c", "TC3c", "TC4c"
        ]
        let readings = keys.compactMap { key -> Double? in
            guard let value = readNumber(key), value >= 20, value <= 110 else { return nil }
            return Double(value)
        }
        return readings.max()
    }

    static func fans() -> [FanReading] {
        guard let count = readInt("FNum"), count > 0 else { return [] }
        return (0..<count).compactMap { index in
            guard let rpm = readNumber("F\(index)Ac"), rpm > 0, rpm < 20_000 else { return nil }
            let name = readString("F\(index)ID") ?? "Fan \(index + 1)"
            return FanReading(id: index, name: name, rpm: rpm)
        }
    }

    private static func readInt(_ key: String) -> Int? {
        readNumber(key)
    }

    private static func readNumber(_ key: String) -> Int? {
        guard let value = read(key) else { return nil }
        let bytes = value.bytes
        switch value.type {
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let number = bytes.withUnsafeBytes { $0.load(as: Float.self) }
            return Int(number.rounded())
        case "fpe2":
            guard bytes.count >= 2 else { return nil }
            let raw = Int(bytes[0]) << 8 | Int(bytes[1])
            return raw >> 2
        case "ui16":
            guard bytes.count >= 2 else { return nil }
            return Int(bytes[0]) << 8 | Int(bytes[1])
        case "ui8 ":
            return bytes.first.map(Int.init)
        default:
            if bytes.count == 1 { return Int(bytes[0]) }
            if bytes.count >= 2 { return Int(bytes[0]) << 8 | Int(bytes[1]) }
            return nil
        }
    }

    private static func readString(_ key: String) -> String? {
        guard let value = read(key) else { return nil }
        let text = String(bytes: value.bytes, encoding: .ascii)?
            .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
        return (text?.isEmpty == false) ? text : nil
    }

    private static func read(_ key: String) -> (type: String, bytes: [UInt8])? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleSMC"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        let service = IOIteratorNext(iterator)
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
        defer { IOServiceClose(connection) }

        var input = SMCKeyData()
        var output = SMCKeyData()
        input.key = smcKey(key)
        input.data8 = 9
        guard call(connection, input: &input, output: &output) else { return nil }
        let size = Int(output.keyInfo.dataSize)
        let type = fourCC(output.keyInfo.dataType)
        input.keyInfo.dataSize = output.keyInfo.dataSize
        input.data8 = 5
        guard call(connection, input: &input, output: &output) else { return nil }
        let bytes = withUnsafeBytes(of: output.bytes) { Array($0.prefix(size)) }
        return (type, bytes)
    }

    private static func fourCC(_ value: UInt32) -> String {
        let chars = [
            UInt8((value >> 24) & 0xff),
            UInt8((value >> 16) & 0xff),
            UInt8((value >> 8) & 0xff),
            UInt8(value & 0xff)
        ]
        return String(bytes: chars, encoding: .ascii) ?? ""
    }

    private static func call(_ connection: io_connect_t, input: inout SMCKeyData, output: inout SMCKeyData) -> Bool {
        var outputSize = MemoryLayout<SMCKeyData>.stride
        let result = IOConnectCallStructMethod(
            connection,
            2,
            &input,
            MemoryLayout<SMCKeyData>.stride,
            &output,
            &outputSize
        )
        return result == KERN_SUCCESS
    }

    private static func smcKey(_ key: String) -> UInt32 {
        var value: UInt32 = 0
        for byte in key.utf8.prefix(4) {
            value = (value << 8) | UInt32(byte)
        }
        return value
    }
}

private struct SMCKeyData {
    var key: UInt32 = 0
    var vers = SMCVersion()
    var pLimitData = SMCPLimitData()
    var keyInfo = SMCKeyInfoData()
    var padding: UInt16 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8) = (
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    )
}

private struct SMCVersion {
    var major: UInt8 = 0
    var minor: UInt8 = 0
    var build: UInt8 = 0
    var reserved: UInt8 = 0
    var release: UInt16 = 0
}

private struct SMCPLimitData {
    var version: UInt16 = 0
    var length: UInt16 = 0
    var cpuPLimit: UInt32 = 0
    var gpuPLimit: UInt32 = 0
    var memPLimit: UInt32 = 0
}

private struct SMCKeyInfoData {
    var dataSize: UInt32 = 0
    var dataType: UInt32 = 0
    var dataAttributes: UInt8 = 0
}
