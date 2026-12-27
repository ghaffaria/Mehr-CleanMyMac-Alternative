import Foundation
import MacCareCore
import XCTest

final class AppScannerTests: XCTestCase {
    func testScanFindsFixtureAppInstallerAndLeftover() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("PrometheusHome-\(UUID().uuidString)", isDirectory: true)
        let apps = home.appendingPathComponent("Applications", isDirectory: true)
        let demo = apps.appendingPathComponent("Demo.app/Contents", isDirectory: true)
        let downloads = home.appendingPathComponent("Downloads", isDirectory: true)
        let prefs = home.appendingPathComponent("Library/Preferences", isDirectory: true)
        try FileManager.default.createDirectory(at: demo, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: prefs, withIntermediateDirectories: true)

        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict>
        <key>CFBundleIdentifier</key><string>local.demo.app</string>
        <key>CFBundleName</key><string>Demo</string>
        <key>CFBundleShortVersionString</key><string>1.2.3</string>
        </dict></plist>
        """
        try plist.write(to: demo.appendingPathComponent("Info.plist"), atomically: true, encoding: .utf8)
        try Data(repeating: 1, count: 8_000).write(to: demo.appendingPathComponent("payload.bin"))
        try Data(repeating: 2, count: 4_000).write(to: downloads.appendingPathComponent("Setup.dmg"))
        try Data("old".utf8).write(to: prefs.appendingPathComponent("com.gone.app.plist"))
        defer { try? FileManager.default.removeItem(at: home) }

        let result = try await AppScanner().scan(
            options: AppScanOptions(
                home: home,
                applicationRoots: [apps],
                installerRoots: [downloads]
            )
        )

        XCTAssertTrue(result.apps.contains { $0.bundleIdentifier == "local.demo.app" && $0.version == "1.2.3" })
        XCTAssertTrue(result.installers.contains { $0.name == "Setup.dmg" })
        XCTAssertTrue(result.leftoverFiles.contains { $0.name == "com.gone.app.plist" })
        XCTAssertFalse(result.leftoverFiles.contains { $0.name == "local.demo.app.plist" })
    }

    func testScanFindsRelatedFilesAndOrphanContainers() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("JamshidRelated-\(UUID().uuidString)", isDirectory: true)
        let apps = home.appendingPathComponent("Applications", isDirectory: true)
        let demo = apps.appendingPathComponent("Demo.app/Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: demo, withIntermediateDirectories: true)
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict>
        <key>CFBundleIdentifier</key><string>local.demo.app</string>
        <key>CFBundleName</key><string>Demo</string>
        </dict></plist>
        """
        try plist.write(to: demo.appendingPathComponent("Info.plist"), atomically: true, encoding: .utf8)

        let relatedRoots = [
            "Library/Containers/local.demo.app",
            "Library/HTTPStorages/local.demo.app",
            "Library/Group Containers/group.local.demo.app",
            "Library/LaunchAgents",
            "Library/Receipts",
            "Library/Containers/com.gone.app"
        ]
        for relative in relatedRoots {
            try FileManager.default.createDirectory(
                at: home.appendingPathComponent(relative),
                withIntermediateDirectories: true
            )
        }
        try Data("agent".utf8).write(to: home.appendingPathComponent("Library/LaunchAgents/local.demo.app.plist"))
        try Data("receipt".utf8).write(to: home.appendingPathComponent("Library/Receipts/local.demo.app.plist"))
        try Data(repeating: 3, count: 2_000).write(to: home.appendingPathComponent("Library/Containers/local.demo.app/data.bin"))
        try Data(repeating: 4, count: 2_000).write(to: home.appendingPathComponent("Library/Containers/com.gone.app/data.bin"))
        defer { try? FileManager.default.removeItem(at: home) }

        let result = try await AppScanner().scan(
            options: AppScanOptions(home: home, applicationRoots: [apps], installerRoots: [])
        )
        let app = try XCTUnwrap(result.apps.first { $0.bundleIdentifier == "local.demo.app" })
        XCTAssertTrue(app.relatedPaths.contains { $0.hasSuffix("Library/Containers/local.demo.app") })
        XCTAssertTrue(app.relatedPaths.contains { $0.hasSuffix("Library/HTTPStorages/local.demo.app") })
        XCTAssertTrue(app.relatedPaths.contains { $0.hasSuffix("Library/Group Containers/group.local.demo.app") })
        XCTAssertTrue(app.relatedPaths.contains { $0.hasSuffix("Library/LaunchAgents/local.demo.app.plist") })
        XCTAssertTrue(app.relatedPaths.contains { $0.hasSuffix("Library/Receipts/local.demo.app.plist") })
        XCTAssertTrue(result.leftoverFiles.contains { $0.path.hasSuffix("Library/Containers/com.gone.app") })
        XCTAssertFalse(result.leftoverFiles.contains { $0.path.hasSuffix("Library/Containers/local.demo.app") })
    }

    func testScanReadsWrappediOSAppInfo() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("PrometheusWrapped-\(UUID().uuidString)", isDirectory: true)
        let apps = home.appendingPathComponent("Applications", isDirectory: true)
        let inner = apps.appendingPathComponent("Coin.app/Wrapper/CoinInner.app/Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict>
        <key>CFBundleIdentifier</key><string>local.coin.app</string>
        <key>CFBundleName</key><string>Coin</string>
        <key>CFBundleShortVersionString</key><string>9.0</string>
        </dict></plist>
        """
        try plist.write(to: inner.appendingPathComponent("Info.plist"), atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: home) }

        let result = try await AppScanner().scan(
            options: AppScanOptions(home: home, applicationRoots: [apps], installerRoots: [])
        )
        XCTAssertTrue(result.apps.contains { $0.bundleIdentifier == "local.coin.app" && $0.version == "9.0" })
        XCTAssertFalse(result.apps.contains { $0.isSuspicious })
    }

    func testTrashRefusesSystemAndHomeRoots() {
        let home = URL(fileURLWithPath: "/tmp/prometheus-home")
        let systemApp = InstalledApp(
            name: "Safari.app",
            path: "/System/Applications/Safari.app",
            bundleIdentifier: "com.apple.Safari",
            version: "1",
            size: 1,
            lastUsed: nil,
            store: .other,
            vendor: "Apple",
            isSystemProtected: true
        )
        let leftoverRoot = AppLeftover(
            name: "Preferences",
            path: home.appendingPathComponent("Library/Preferences").path,
            size: 1,
            kind: .leftoverFile
        )
        XCTAssertFalse(AppTrashService.canTrashApp(systemApp, home: home))
        XCTAssertFalse(AppTrashService.canTrashLeftover(leftoverRoot, home: home))
    }

    func testTrashMovesOnlyFixtureLeftover() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("PrometheusTrash-\(UUID().uuidString)", isDirectory: true)
        let downloads = home.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        let dmg = downloads.appendingPathComponent("Old.dmg")
        try Data("dmg".utf8).write(to: dmg)
        defer { try? FileManager.default.removeItem(at: home) }

        let item = AppLeftover(name: "Old.dmg", path: dmg.path, size: 3, kind: .installer)
        XCTAssertTrue(AppTrashService.canTrashLeftover(item, home: home))
        try AppTrashService.moveLeftoverToTrash(item, home: home)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dmg.path))
    }

    func testTrashRefusesEscapedAndSymlinkPaths() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("PrometheusPath-\(UUID().uuidString)", isDirectory: true)
        let downloads = home.appendingPathComponent("Downloads", isDirectory: true)
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("prometheus-outside-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try Data("keep".utf8).write(to: outside)
        let link = downloads.appendingPathComponent("escape")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
        defer {
            try? FileManager.default.removeItem(at: home)
            try? FileManager.default.removeItem(at: outside)
        }

        let escaped = AppLeftover(
            name: "passwd",
            path: downloads.appendingPathComponent("../.ssh/authorized_keys").path,
            size: 1,
            kind: .leftoverFile
        )
        let symlink = AppLeftover(name: "escape", path: link.path, size: 1, kind: .leftoverFile)
        XCTAssertFalse(AppTrashService.canTrashLeftover(escaped, home: home))
        XCTAssertFalse(AppTrashService.canTrashLeftover(symlink, home: home))
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
    }
}
