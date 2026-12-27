import Foundation

public struct PingResult: Sendable, Equatable {
    public var host: String
    public var reachable: Bool
    public var milliseconds: Double?
    public var message: String

    public init(host: String, reachable: Bool, milliseconds: Double?, message: String) {
        self.host = host
        self.reachable = reachable
        self.milliseconds = milliseconds
        self.message = message
    }
}

public enum PingHost {
    public static let defaultInternet = "8.8.8.8"
    public static let defaultLocal = "192.168.1.1"

    public static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func isValid(_ value: String) -> Bool {
        let host = normalized(value)
        guard !host.isEmpty, host.count <= 253 else { return false }
        guard !host.hasPrefix("-"), !host.hasPrefix(".") else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-:")
        return host.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}

public enum PingService {
    public static func ping(_ host: String, timeoutMilliseconds: Int = 2000) -> PingResult {
        let target = PingHost.normalized(host)
        guard PingHost.isValid(target) else {
            return PingResult(host: target, reachable: false, milliseconds: nil, message: "Enter an IP address or host name.")
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/sbin/ping")
        // Connect the ICMP socket to the selected peer and avoid reverse DNS lookups.
        process.arguments = ["--apple-connect", "-n", "-c", "1", "-W", "\(timeoutMilliseconds)", "--", target]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return PingResult(host: target, reachable: false, milliseconds: nil, message: error.localizedDescription)
        }

        let text = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        if process.terminationStatus == 0, let milliseconds = parseMilliseconds(text) {
            return PingResult(
                host: target,
                reachable: true,
                milliseconds: milliseconds,
                message: String(format: "%.1f ms", milliseconds)
            )
        }
        return PingResult(host: target, reachable: false, milliseconds: nil, message: "No reply")
    }

    public static func parseMilliseconds(_ output: String) -> Double? {
        guard let range = output.range(of: #"time[=<]([0-9.]+)\s*ms"#, options: .regularExpression) else {
            return nil
        }
        let match = String(output[range])
        let number = match
            .replacingOccurrences(of: "time=", with: "")
            .replacingOccurrences(of: "time<", with: "")
            .replacingOccurrences(of: "ms", with: "")
            .trimmingCharacters(in: .whitespaces)
        return Double(number)
    }
}

public struct LocalNetworkSnapshot: Sendable, Equatable {
    public var interfaceName: String
    public var localAddress: String
    public var gateway: String

    public init(interfaceName: String, localAddress: String, gateway: String) {
        self.interfaceName = interfaceName
        self.localAddress = localAddress
        self.gateway = gateway
    }
}

public enum LocalNetworkService {
    public static func snapshot() -> LocalNetworkSnapshot {
        let route = defaultRoute()
        let address = ipv4Address(for: route.interface) ?? firstIPv4() ?? "Unavailable"
        return LocalNetworkSnapshot(
            interfaceName: route.interface.isEmpty ? "Unavailable" : route.interface,
            localAddress: address,
            gateway: route.gateway.isEmpty ? "Unavailable" : route.gateway
        )
    }

    public static func lookup(_ host: String) -> String {
        let target = PingHost.normalized(host)
        guard PingHost.isValid(target) else { return "Enter a host name or IP address." }
        var hints = addrinfo(
            ai_flags: AI_ADDRCONFIG,
            ai_family: AF_UNSPEC,
            ai_socktype: SOCK_STREAM,
            ai_protocol: 0,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil
        )
        var result: UnsafeMutablePointer<addrinfo>?
        let status = getaddrinfo(target, nil, &hints, &result)
        guard status == 0, let first = result else {
            return "Could not resolve \(target)."
        }
        defer { freeaddrinfo(first) }

        var addresses: [String] = []
        var pointer: UnsafeMutablePointer<addrinfo>? = first
        while let current = pointer {
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let nameStatus = getnameinfo(
                current.pointee.ai_addr,
                current.pointee.ai_addrlen,
                &buffer,
                socklen_t(buffer.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            if nameStatus == 0 {
                let address = Self.string(from: buffer)
                if !addresses.contains(address) {
                    addresses.append(address)
                }
            }
            pointer = current.pointee.ai_next
        }
        return addresses.isEmpty ? "Could not resolve \(target)." : addresses.joined(separator: ", ")
    }

    private static func string(from buffer: [CChar]) -> String {
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func defaultRoute() -> (interface: String, gateway: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/sbin/route")
        process.arguments = ["-n", "get", "default"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return ("", "")
        }
        let text = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        var interface = ""
        var gateway = ""
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            if parts[0] == "interface" { interface = parts[1] }
            if parts[0] == "gateway" { gateway = parts[1] }
        }
        return (interface, gateway)
    }

    private static func ipv4Address(for interface: String) -> String? {
        addresses().first { $0.interface == interface }?.address
    }

    private static func firstIPv4() -> String? {
        addresses().first?.address
    }

    private static func addresses() -> [(interface: String, address: String)] {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return [] }
        defer { freeifaddrs(first) }
        var found: [(String, String)] = []
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let name = String(cString: current.pointee.ifa_name)
            if name != "lo0",
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_INET) {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                    found.append((name, Self.string(from: hostname)))
                }
            }
            pointer = current.pointee.ifa_next
        }
        return found
    }
}

public enum FullDiskAccessService {
    public static func isGranted(home: URL = URL(fileURLWithPath: NSHomeDirectory())) -> Bool {
        let candidates = [
            home.appendingPathComponent("Library/Application Support/com.apple.TCC/TCC.db").path,
            home.appendingPathComponent("Library/Mail").path,
            home.appendingPathComponent("Library/Safari").path
        ]
        return candidates.contains { FileManager.default.isReadableFile(atPath: $0) }
    }
}
