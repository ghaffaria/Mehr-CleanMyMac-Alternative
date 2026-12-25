import Darwin
import Foundation

public struct ProcessUsage: Identifiable, Hashable, Sendable {
    public var id: Int32 { pid }
    public var pid: Int32
    public var name: String
    public var path: String
    public var cpuPercent: Double
    public var memoryBytes: Int64

    public init(pid: Int32, name: String, path: String, cpuPercent: Double, memoryBytes: Int64) {
        self.pid = pid
        self.name = name
        self.path = path
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
    }
}

public struct BrowserUsage: Identifiable, Hashable, Sendable {
    public var id: String { name }
    public var name: String
    public var processCount: Int
    public var cpuPercent: Double
    public var memoryBytes: Int64
    public var tabCount: Int?

    public init(name: String, processCount: Int, cpuPercent: Double, memoryBytes: Int64, tabCount: Int?) {
        self.name = name
        self.processCount = processCount
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
        self.tabCount = tabCount
    }
}

public struct UsageAlert: Identifiable, Hashable, Sendable {
    public var id: String { title }
    public var title: String
    public var detail: String
    public var severity: String

    public init(title: String, detail: String, severity: String) {
        self.title = title
        self.detail = detail
        self.severity = severity
    }
}

public struct PerformanceMonitorSnapshot: Sendable {
    public var processes: [ProcessUsage]
    public var browsers: [BrowserUsage]
    public var alerts: [UsageAlert]

    public init(processes: [ProcessUsage] = [], browsers: [BrowserUsage] = [], alerts: [UsageAlert] = []) {
        self.processes = processes
        self.browsers = browsers
        self.alerts = alerts
    }
}

public enum PerformanceMonitor {
    public static func snapshot(home: URL, systemHome: Bool) -> PerformanceMonitorSnapshot {
        if !systemHome {
            return fixtureSnapshot(home: home)
        }
        let processes = sampleProcesses()
        let browsers = browserUsage(from: processes, includeTabCounts: true)
        let alerts = usageAlerts(processes: processes)
        return PerformanceMonitorSnapshot(processes: processes, browsers: browsers, alerts: alerts)
    }

    public static func browsers(from processes: [ProcessUsage]) -> [BrowserUsage] {
        browserUsage(from: processes, includeTabCounts: false)
    }

    public static func alerts(cpuSamples: [Double], memorySamples: [Double], processes: [ProcessUsage]) -> [UsageAlert] {
        var alerts: [UsageAlert] = []
        if sustained(cpuSamples, threshold: 0.80) {
            let top = processes.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(3).map(\.name).joined(separator: ", ")
            alerts.append(
                UsageAlert(
                    title: "High CPU",
                    detail: "CPU stayed above 80% during the scan. Top processes: \(top.isEmpty ? "unavailable" : top).",
                    severity: "warning"
                )
            )
        }
        if sustained(memorySamples, threshold: 0.85) {
            let top = processes.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(3).map(\.name).joined(separator: ", ")
            alerts.append(
                UsageAlert(
                    title: "High Memory",
                    detail: "Memory stayed above 85% during the scan. Top processes: \(top.isEmpty ? "unavailable" : top).",
                    severity: "warning"
                )
            )
        }
        return alerts
    }

    private static func fixtureSnapshot(home: URL) -> PerformanceMonitorSnapshot {
        let url = home.appendingPathComponent("Library/Application Support/Mehr/vayu-snapshot.json")
        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return PerformanceMonitorSnapshot()
        }
        let processes = (object["processes"] as? [[String: Any]] ?? []).compactMap { row -> ProcessUsage? in
            guard let pid = row["pid"] as? Int, let name = row["name"] as? String else { return nil }
            return ProcessUsage(
                pid: Int32(pid),
                name: name,
                path: row["path"] as? String ?? "",
                cpuPercent: row["cpuPercent"] as? Double ?? 0,
                memoryBytes: Int64(row["memoryBytes"] as? Int ?? 0)
            )
        }
        let browsers = (object["browsers"] as? [[String: Any]] ?? []).compactMap { row -> BrowserUsage? in
            guard let name = row["name"] as? String else { return nil }
            return BrowserUsage(
                name: name,
                processCount: row["processCount"] as? Int ?? 0,
                cpuPercent: row["cpuPercent"] as? Double ?? 0,
                memoryBytes: Int64(row["memoryBytes"] as? Int ?? 0),
                tabCount: row["tabCount"] as? Int
            )
        }
        let alerts = (object["alerts"] as? [[String: Any]] ?? []).compactMap { row -> UsageAlert? in
            guard let title = row["title"] as? String else { return nil }
            return UsageAlert(
                title: title,
                detail: row["detail"] as? String ?? "",
                severity: row["severity"] as? String ?? "warning"
            )
        }
        return PerformanceMonitorSnapshot(processes: processes, browsers: browsers, alerts: alerts)
    }

    private static func sampleProcesses() -> [ProcessUsage] {
        let first = processTimes()
        Thread.sleep(forTimeInterval: 0.35)
        let second = processTimes()
        let elapsed = 0.35
        return second.values.map { current in
            let previous = first[current.pid]
            let delta = max(0, current.cpuNanos - (previous?.cpuNanos ?? current.cpuNanos))
            let cpu = elapsed > 0 ? (Double(delta) / (elapsed * 1_000_000_000)) * 100 : 0
            return ProcessUsage(
                pid: current.pid,
                name: current.name,
                path: current.path,
                cpuPercent: cpu,
                memoryBytes: current.memoryBytes
            )
        }
        .sorted { lhs, rhs in
            if lhs.cpuPercent == rhs.cpuPercent {
                return lhs.memoryBytes > rhs.memoryBytes
            }
            return lhs.cpuPercent > rhs.cpuPercent
        }
    }

    private static func processTimes() -> [Int32: (pid: Int32, name: String, path: String, cpuNanos: UInt64, memoryBytes: Int64)] {
        let byteCount = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard byteCount > 0 else { return [:] }
        var pids = [pid_t](repeating: 0, count: Int(byteCount) / MemoryLayout<pid_t>.stride + 32)
        let written = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        let count = max(0, Int(written) / MemoryLayout<pid_t>.stride)
        var result: [Int32: (pid: Int32, name: String, path: String, cpuNanos: UInt64, memoryBytes: Int64)] = [:]
        for pid in pids.prefix(count) where pid > 0 {
            var info = proc_taskinfo()
            let size = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, Int32(MemoryLayout<proc_taskinfo>.stride))
            guard size == Int32(MemoryLayout<proc_taskinfo>.stride) else { continue }
            var pathBuffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
            let pathLength = proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
            let path: String
            if pathLength > 0 {
                let bytes = pathBuffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                path = String(decoding: bytes, as: UTF8.self)
            } else {
                path = ""
            }
            let name = path.isEmpty ? "pid \(pid)" : URL(fileURLWithPath: path).lastPathComponent
            result[pid] = (
                pid: pid,
                name: name,
                path: path,
                cpuNanos: info.pti_total_user + info.pti_total_system,
                memoryBytes: Int64(info.pti_resident_size)
            )
        }
        return result
    }

    private static func browserUsage(from processes: [ProcessUsage], includeTabCounts: Bool) -> [BrowserUsage] {
        let groups = Dictionary(grouping: processes.compactMap { process -> (String, ProcessUsage)? in
            guard let name = browserName(for: process) else { return nil }
            return (name, process)
        }, by: \.0)

        return groups.map { name, rows in
            let items = rows.map(\.1)
            return BrowserUsage(
                name: name,
                processCount: items.count,
                cpuPercent: items.reduce(0) { $0 + $1.cpuPercent },
                memoryBytes: items.reduce(0) { $0 + $1.memoryBytes },
                tabCount: includeTabCounts ? tabCount(for: name) : nil
            )
        }
        .sorted { $0.memoryBytes > $1.memoryBytes }
    }

    private static func browserName(for process: ProcessUsage) -> String? {
        let path = process.path.lowercased()
        let name = process.name.lowercased()
        let browsers: [(String, [String])] = [
            ("Safari", ["/safari.app/", "safari", "com.apple.webkit"]),
            ("Google Chrome", ["/google chrome.app/", "google chrome"]),
            ("Firefox", ["/firefox.app/", "firefox"]),
            ("Microsoft Edge", ["/microsoft edge.app/", "microsoft edge"]),
            ("Brave", ["/brave browser.app/", "brave browser"]),
            ("Dia", ["/dia.app/", "dia"]),
            ("DuckDuckGo", ["/duckduckgo.app/", "duckduckgo"]),
            ("Arc", ["/arc.app/", "arc"])
        ]
        for (title, needles) in browsers {
            if needles.contains(where: { path.contains($0) || name == $0 || name.hasPrefix($0 + " ") || name.contains($0) }) {
                if title == "Dia", !(path.contains("/dia.app/") || name == "dia") { continue }
                if title == "Arc", !(path.contains("/arc.app/") || name == "arc") { continue }
                return title
            }
        }
        return nil
    }

    private static func tabCount(for browser: String) -> Int? {
        let appName: String
        switch browser {
        case "Safari": appName = "Safari"
        case "Google Chrome": appName = "Google Chrome"
        case "Microsoft Edge": appName = "Microsoft Edge"
        case "Brave": appName = "Brave Browser"
        default: return nil
        }
        let script = """
        tell application "System Events"
          if not (exists process "\(appName)") then return -1
        end tell
        tell application "\(appName)"
          set tabTotal to 0
          repeat with w in windows
            set tabTotal to tabTotal + (count of tabs of w)
          end repeat
          return tabTotal
        end tell
        """
        guard let output = runAppleScript(script, timeout: 2), let value = Int(output.trimmingCharacters(in: .whitespacesAndNewlines)), value >= 0 else {
            return nil
        }
        return value
    }

    private static func usageAlerts(processes: [ProcessUsage]) -> [UsageAlert] {
        var cpuSamples: [Double] = []
        var memorySamples: [Double] = []
        let sampler = SystemMetricsSampler()
        for _ in 0..<3 {
            let snapshot = sampler.sample()
            cpuSamples.append(snapshot.cpuUsage)
            let ratio = snapshot.memoryTotal > 0 ? Double(snapshot.memoryUsed) / Double(snapshot.memoryTotal) : 0
            memorySamples.append(ratio)
            Thread.sleep(forTimeInterval: 0.25)
        }
        return alerts(cpuSamples: cpuSamples, memorySamples: memorySamples, processes: processes)
    }

    private static func sustained(_ samples: [Double], threshold: Double) -> Bool {
        guard samples.count >= 3 else { return false }
        return samples.allSatisfy { $0 >= threshold }
    }

    private static func runAppleScript(_ source: String, timeout: TimeInterval) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return nil
        }
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            process.terminate()
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)
    }
}
