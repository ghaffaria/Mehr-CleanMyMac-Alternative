import Foundation
import MacCareCore
import XCTest

final class PerformanceScannerTests: XCTestCase {
    func testScanFindsFixtureLoginItemsAndBackgroundAgents() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("VayuHome-\(UUID().uuidString)", isDirectory: true)
        let library = home.appendingPathComponent("Library", isDirectory: true)
        let agents = library.appendingPathComponent("LaunchAgents", isDirectory: true)
        try FileManager.default.createDirectory(at: agents, withIntermediateDirectories: true)

        let app = home.appendingPathComponent("Demo.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let loginPlist: [[String: String]] = [["name": "Demo.app", "path": app.path]]
        let loginData = try PropertyListSerialization.data(fromPropertyList: loginPlist, format: .xml, options: 0)
        try loginData.write(to: library.appendingPathComponent("LoginItems.plist"))

        let program = home.appendingPathComponent("helper")
        try Data("ok".utf8).write(to: program)
        try writeAgent(
            at: agents.appendingPathComponent("local.arg.helper.plist"),
            label: "local.arg.helper",
            program: program.path
        )
        defer { try? FileManager.default.removeItem(at: home) }

        let result = try PerformanceScanner().scan(
            home: home,
            includeSystemLoginItems: false,
            includeSharedAgents: false
        )
        XCTAssertEqual(result.items(of: .loginItem).map(\.name), ["Demo.app"])
        XCTAssertEqual(result.items(of: .backgroundItem).map(\.name), ["local.arg.helper.plist"])
        XCTAssertTrue(result.items(of: .backgroundItem).allSatisfy(\.programExists))
    }

    func testMonitorReadsFixtureProcessesBrowsersAndAlerts() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("VayuMonitor-\(UUID().uuidString)", isDirectory: true)
        let folder = home.appendingPathComponent("Library/Application Support/Mehr", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let json = """
        {
          "processes": [{"pid": 42, "name": "Demo", "path": "/tmp/Demo", "cpuPercent": 12.5, "memoryBytes": 2048}],
          "browsers": [{"name": "Safari", "processCount": 3, "cpuPercent": 4.0, "memoryBytes": 4096, "tabCount": 5}],
          "alerts": [{"title": "High CPU", "detail": "CPU stayed high", "severity": "warning"}]
        }
        """
        try json.write(to: folder.appendingPathComponent("vayu-snapshot.json"), atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: home) }

        let snapshot = PerformanceMonitor.snapshot(home: home, systemHome: false)
        XCTAssertEqual(snapshot.processes.map(\.name), ["Demo"])
        XCTAssertEqual(snapshot.browsers.first?.tabCount, 5)
        XCTAssertEqual(snapshot.alerts.map(\.title), ["High CPU"])
        XCTAssertTrue(PerformanceMonitor.alerts(cpuSamples: [0.9, 0.91, 0.88], memorySamples: [0.2, 0.2, 0.2], processes: snapshot.processes).contains { $0.title == "High CPU" })
        XCTAssertTrue(PerformanceMonitor.alerts(cpuSamples: [0.9, 0.2, 0.9], memorySamples: [0.2, 0.2, 0.2], processes: snapshot.processes).isEmpty)
    }

    func testRemoveTouchesOnlyFixtureItems() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("VayuTrash-\(UUID().uuidString)", isDirectory: true)
        let library = home.appendingPathComponent("Library", isDirectory: true)
        let agents = library.appendingPathComponent("LaunchAgents", isDirectory: true)
        try FileManager.default.createDirectory(at: agents, withIntermediateDirectories: true)
        let plist = agents.appendingPathComponent("local.arg.remove.plist")
        try writeAgent(at: plist, label: "local.arg.remove", program: "/usr/bin/true")

        let app = home.appendingPathComponent("RemoveMe.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let loginPlist: [[String: String]] = [["name": "RemoveMe.app", "path": app.path]]
        let loginData = try PropertyListSerialization.data(fromPropertyList: loginPlist, format: .xml, options: 0)
        try loginData.write(to: library.appendingPathComponent("LoginItems.plist"))
        defer { try? FileManager.default.removeItem(at: home) }

        let background = PerformanceItem(
            name: "local.arg.remove.plist",
            label: "local.arg.remove",
            path: plist.path,
            program: "/usr/bin/true",
            kind: .backgroundItem,
            runAtLoad: true,
            programExists: true
        )
        let login = PerformanceItem(
            name: "RemoveMe.app",
            label: "RemoveMe.app",
            path: app.path,
            program: app.path,
            kind: .loginItem,
            runAtLoad: true,
            programExists: true
        )
        let shared = PerformanceItem(
            name: "shared.plist",
            label: "shared",
            path: "/Library/LaunchAgents/shared.plist",
            program: "/usr/bin/true",
            kind: .backgroundItem,
            runAtLoad: true,
            programExists: true,
            isShared: true
        )

        XCTAssertFalse(PerformanceTrashService.canRemove(shared, home: home, systemHome: false))
        try PerformanceTrashService.remove(background, home: home, systemHome: false)
        try PerformanceTrashService.remove(login, home: home, systemHome: false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: plist.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: app.path))
    }

    private func writeAgent(at url: URL, label: String, program: String) throws {
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [program],
            "RunAtLoad": true
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: url)
    }
}
