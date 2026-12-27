import Foundation
import MacCareCore
import XCTest

final class ProtectionScannerTests: XCTestCase {
    func testScanFindsFixturePrivacyPermissionsAndAccess() throws {
        let home = try makeFixtureHome()
        defer { try? FileManager.default.removeItem(at: home) }

        let result = try ProtectionScanner().scan(home: home)
        XCTAssertTrue(result.items(of: .privacy).contains { $0.name == "Recently Opened Documents" })
        XCTAssertTrue(result.items(of: .privacy).contains { $0.name.contains("Safari History") })
        XCTAssertTrue(result.items(of: .permissions).contains { $0.group == "Camera" })
        XCTAssertTrue(result.items(of: .systemSecurity).contains { $0.name == "FileVault" && $0.severity == .warning })
        XCTAssertTrue(result.items(of: .accessSharing).contains { $0.name == "Remote Login (SSH)" && $0.severity == .warning })
        XCTAssertTrue(result.items(of: .downloads).contains { $0.name == "InstallMe.dmg" })
        XCTAssertTrue(result.items(of: .accessSharing).contains { $0.name == "SSH authorized keys" })
        XCTAssertTrue(result.items(of: .xprotect).contains { $0.name == "XProtect Definitions" && $0.severity == .ok })
        XCTAssertTrue(result.items(of: .xprotect).contains { $0.detail.contains("does not scan files for malware") })
    }

    func testRemoveTouchesOnlyFixturePrivacyItems() throws {
        let home = try makeFixtureHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let outsider = FileManager.default.temporaryDirectory.appendingPathComponent("bahram-outsider-\(UUID().uuidString)")
        try Data("keep".utf8).write(to: outsider)
        defer { try? FileManager.default.removeItem(at: outsider) }

        let result = try ProtectionScanner().scan(home: home)
        let recent = try XCTUnwrap(result.items.first { $0.name == "Recently Opened Documents" })
        let download = try XCTUnwrap(result.items.first { $0.name == "InstallMe.dmg" })
        let blocked = ProtectionItem(
            id: outsider.path,
            name: "Outside",
            detail: "Should stay",
            path: outsider.path,
            category: .privacy,
            group: "Recent Items Lists",
            severity: .info,
            removable: true
        )

        let outcome = ProtectionPrivacyService.remove(items: [recent, download, blocked], home: home)
        XCTAssertEqual(Set(outcome.removed.map(\.name)), Set(["Recently Opened Documents", "InstallMe.dmg"]))
        XCTAssertEqual(outcome.failed.map(\.name), ["Outside"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: recent.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: download.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: outsider.path))
    }

    func testFirefoxHistoryClearKeepsBookmarks() throws {
        let home = try makeFixtureHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let places = try makeFirefoxPlaces(in: home)

        let item = firefoxHistoryItem(path: places.path)
        let outcome = ProtectionPrivacyService.remove(items: [item], home: home)

        XCTAssertEqual(outcome.removed.map(\.name), [item.name])
        XCTAssertTrue(outcome.failed.isEmpty)
        XCTAssertEqual(outcome.receipts.count, 1)
        XCTAssertEqual(try sqlValue(places, "SELECT COUNT(*) FROM moz_historyvisits;"), "0")
        XCTAssertEqual(try sqlValue(places, "SELECT url FROM moz_places;"), "https://bookmark.example")
        XCTAssertEqual(try sqlValue(places, "SELECT title FROM moz_bookmarks;"), "Saved")
    }

    func testFirefoxHistoryClearFailsWhenDatabaseIsLocked() throws {
        let home = try makeFixtureHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let places = try makeFirefoxPlaces(in: home)
        let locker = try holdExclusiveLock(on: places)
        defer {
            locker.terminate()
            locker.waitUntilExit()
        }

        let item = firefoxHistoryItem(path: places.path)
        let outcome = ProtectionPrivacyService.remove(items: [item], home: home)

        XCTAssertTrue(outcome.removed.isEmpty)
        XCTAssertEqual(outcome.failed.map(\.name), [item.name])
        XCTAssertTrue(outcome.receipts.isEmpty)

        locker.terminate()
        locker.waitUntilExit()
        XCTAssertEqual(try sqlValue(places, "SELECT COUNT(*) FROM moz_historyvisits;"), "2")
        XCTAssertEqual(try sqlValue(places, "SELECT COUNT(*) FROM moz_bookmarks;"), "1")
    }

    private func makeFixtureHome() throws -> URL {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("BahramHome-\(UUID().uuidString)", isDirectory: true)
        let lists = home.appendingPathComponent("Library/Application Support/com.apple.sharedfilelist", isDirectory: true)
        let safari = home.appendingPathComponent("Library/Safari", isDirectory: true)
        let tcc = home.appendingPathComponent("Library/Application Support/com.apple.TCC", isDirectory: true)
        let protection = home.appendingPathComponent("Library/Protection", isDirectory: true)
        let downloads = home.appendingPathComponent("Downloads", isDirectory: true)
        let ssh = home.appendingPathComponent(".ssh", isDirectory: true)
        for folder in [lists, safari, tcc, protection, downloads, ssh] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }

        try Data("file:///Users/demo/Report.pdf file:///Users/demo/Notes.txt".utf8)
            .write(to: lists.appendingPathComponent("com.apple.LSSharedFileList.RecentDocuments.sfl2"))

        let history = safari.appendingPathComponent("History.db")
        try runSQL(history, "CREATE TABLE history_items(id INTEGER PRIMARY KEY, url TEXT); INSERT INTO history_items(url) VALUES ('https://example.local');")

        let tccDB = tcc.appendingPathComponent("TCC.db")
        try runSQL(
            tccDB,
            "CREATE TABLE access(client TEXT, service TEXT, auth_value INTEGER); INSERT INTO access VALUES ('/Applications/Demo.app', 'kTCCServiceCamera', 2);"
        )

        let status: [String: String] = [
            "fileVault": "off",
            "firewall": "on",
            "stealth": "off",
            "gatekeeper": "on",
            "sip": "on",
            "autoLogin": "",
            "guest": "off",
            "remoteLogin": "on",
            "screenSharing": "off",
            "fileSharing": "off",
            "remoteManagement": "off"
        ]
        try JSONSerialization.data(withJSONObject: status).write(to: protection.appendingPathComponent("status.json"))
        let xprotect: [String: String] = [
            "path": protection.appendingPathComponent("XProtect.bundle").path,
            "version": "5380",
            "updated": "Dec 15, 2026",
            "definitions": "on",
            "appVersion": "171",
            "appPath": protection.appendingPathComponent("XProtect.app").path,
            "stale": "off"
        ]
        try JSONSerialization.data(withJSONObject: xprotect).write(to: protection.appendingPathComponent("xprotect.json"))
        try JSONSerialization.data(withJSONObject: [["port": 22, "process": "sshd"]]).write(to: protection.appendingPathComponent("listeners.json"))

        let dmg = downloads.appendingPathComponent("InstallMe.dmg")
        try Data("fixture".utf8).write(to: dmg)
        let xattr = Process()
        xattr.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        xattr.arguments = ["-w", "com.apple.quarantine", "0081;00000000;Mehr;", dmg.path]
        try xattr.run()
        xattr.waitUntilExit()

        try Data("ssh-ed25519 AAAATEST fixture\n".utf8).write(to: ssh.appendingPathComponent("authorized_keys"))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ssh.path)
        return home
    }

    private func makeFirefoxPlaces(in home: URL) throws -> URL {
        let profile = home.appendingPathComponent("Library/Application Support/Firefox/Profiles/demo.default", isDirectory: true)
        try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
        let places = profile.appendingPathComponent("places.sqlite")
        try runSQL(
            places,
            """
            CREATE TABLE moz_places(id INTEGER PRIMARY KEY, url TEXT);
            CREATE TABLE moz_historyvisits(id INTEGER PRIMARY KEY, place_id INTEGER);
            CREATE TABLE moz_bookmarks(id INTEGER PRIMARY KEY, fk INTEGER, title TEXT);
            INSERT INTO moz_places(id, url) VALUES (1, 'https://history.example');
            INSERT INTO moz_places(id, url) VALUES (2, 'https://bookmark.example');
            INSERT INTO moz_historyvisits(id, place_id) VALUES (1, 1);
            INSERT INTO moz_historyvisits(id, place_id) VALUES (2, 2);
            INSERT INTO moz_bookmarks(id, fk, title) VALUES (1, 2, 'Saved');
            """
        )
        return places
    }

    private func firefoxHistoryItem(path: String) -> ProtectionItem {
        ProtectionItem(
            id: path,
            name: "Firefox History · demo.default",
            detail: "Local browsing history stored on this Mac.",
            path: path,
            category: .privacy,
            group: "Browsers",
            severity: .info,
            removable: true
        )
    }

    private func holdExclusiveLock(on database: URL) throws -> Process {
        let input = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        process.arguments = [database.path]
        process.standardInput = input
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        input.fileHandleForWriting.write(Data("PRAGMA locking_mode=EXCLUSIVE;\nBEGIN EXCLUSIVE;\nSELECT 1;\n".utf8))
        Thread.sleep(forTimeInterval: 0.2)
        XCTAssertTrue(process.isRunning)
        return process
    }

    private func sqlValue(_ url: URL, _ sql: String) throws -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        process.arguments = [url.path, sql]
        process.standardOutput = output
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        return String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func runSQL(_ url: URL, _ sql: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        process.arguments = [url.path, sql]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
    }
}
