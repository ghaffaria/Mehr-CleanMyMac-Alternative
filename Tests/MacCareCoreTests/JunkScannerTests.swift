import Foundation
import MacCareCore
import XCTest

final class JunkScannerTests: XCTestCase {
    func testScanFindsFixtureCachesLogsAndAIJunk() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("HestiaHome-\(UUID().uuidString)", isDirectory: true)
        let cache = home.appendingPathComponent("Library/Caches/go-build", isDirectory: true)
        let logs = home.appendingPathComponent("Library/Logs/Claude", isDirectory: true)
        let cursorCache = home.appendingPathComponent("Library/Application Support/Cursor/Cache", isDirectory: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: cursorCache, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 40_000).write(to: cache.appendingPathComponent("a.bin"))
        try Data(repeating: 2, count: 20_000).write(to: logs.appendingPathComponent("b.log"))
        try Data(repeating: 3, count: 10_000).write(to: cursorCache.appendingPathComponent("c.bin"))
        defer { try? FileManager.default.removeItem(at: home) }

        let result = try await JunkScanner().scan(home: home)
        XCTAssertTrue(result.items.contains { $0.category == .devToolCaches && $0.name == "Go Build Cache" })
        XCTAssertFalse(result.items.contains { $0.category == .userCache && $0.name == "go-build" })
        XCTAssertTrue(result.items.contains { $0.category == .userLogs && $0.name == "Claude" })
        XCTAssertTrue(result.items.contains { $0.category == .aiJunk && $0.name == "Cursor" })
        XCTAssertGreaterThan(result.totalSize, 60_000)
    }

    func testScanFindsNewCleanupCategoriesInFixture() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("AnahitaExtra-\(UUID().uuidString)", isDirectory: true)
        let folders = [
            "Library/Developer/Xcode/DerivedData/Demo",
            "Library/Caches/Homebrew",
            ".npm",
            "Library/Caches/pip",
            "Library/Containers/com.docker.docker",
            ".Trash",
            "Library/Mail Downloads",
            "Projects/DemoApp/node_modules/pkg",
            "Projects/DemoRust/target/debug"
        ]
        for folder in folders {
            try FileManager.default.createDirectory(at: home.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        try Data(repeating: 1, count: 4_000).write(to: home.appendingPathComponent("Library/Developer/Xcode/DerivedData/Demo/a.bin"))
        try Data(repeating: 1, count: 4_000).write(to: home.appendingPathComponent("Library/Caches/Homebrew/b.bin"))
        try Data(repeating: 1, count: 4_000).write(to: home.appendingPathComponent(".npm/c.bin"))
        try Data(repeating: 1, count: 4_000).write(to: home.appendingPathComponent("Library/Caches/pip/d.bin"))
        try Data(repeating: 1, count: 4_000).write(to: home.appendingPathComponent("Library/Containers/com.docker.docker/e.bin"))
        try Data(repeating: 1, count: 4_000).write(to: home.appendingPathComponent(".Trash/old.txt"))
        try Data(repeating: 1, count: 4_000).write(to: home.appendingPathComponent("Library/Mail Downloads/note.pdf"))
        try Data(repeating: 1, count: 4_000).write(to: home.appendingPathComponent("Projects/DemoApp/node_modules/pkg/f.bin"))
        try "// rust".write(to: home.appendingPathComponent("Projects/DemoRust/Cargo.toml"), atomically: true, encoding: .utf8)
        try Data(repeating: 1, count: 4_000).write(to: home.appendingPathComponent("Projects/DemoRust/target/debug/g.bin"))
        defer { try? FileManager.default.removeItem(at: home) }

        let result = try await JunkScanner().scan(home: home)
        XCTAssertTrue(result.items.contains { $0.category == .xcodeJunk })
        XCTAssertTrue(result.items.contains { $0.category == .homebrewCache })
        XCTAssertTrue(result.items.contains { $0.category == .nodeCache })
        XCTAssertTrue(result.items.contains { $0.category == .devToolCaches && $0.name == "pip Cache" })
        XCTAssertTrue(result.items.contains { $0.category == .dockerCache })
        XCTAssertTrue(result.items.contains { $0.category == .trashBins && $0.reviewRequired })
        XCTAssertTrue(result.items.contains { $0.category == .mailAttachments && $0.reviewRequired })
        XCTAssertTrue(result.items.contains { $0.category == .nodeModules && $0.reviewRequired })
        XCTAssertTrue(result.items.contains { $0.category == .rustTargets && $0.reviewRequired })
    }

    func testTrashMovesOnlyFixtureItem() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("HestiaTrash-\(UUID().uuidString)", isDirectory: true)
        let cache = home.appendingPathComponent("Library/Caches/demo", isDirectory: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try Data("demo".utf8).write(to: cache.appendingPathComponent("x.bin"))
        defer { try? FileManager.default.removeItem(at: home) }

        let item = JunkItem(name: "demo", path: cache.path, size: 4, category: .userCache)
        XCTAssertTrue(JunkTrashService.canTrash(item, home: home))
        try JunkTrashService.moveToTrash(item, home: home)
        XCTAssertFalse(FileManager.default.fileExists(atPath: cache.path))
    }

    func testTrashRefusesHomeAndOutsideRoots() {
        let home = URL(fileURLWithPath: "/tmp/hestia-home")
        let homeItem = JunkItem(name: "home", path: home.path, size: 1, category: .userCache)
        let outside = JunkItem(name: "docs", path: "/tmp/hestia-home/Documents", size: 1, category: .userCache)
        XCTAssertFalse(JunkTrashService.canTrash(homeItem, home: home))
        XCTAssertFalse(JunkTrashService.canTrash(outside, home: home))
    }

    func testAIJunkReceiptsUseEachPathSize() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("AnahitaAIJunk-\(UUID().uuidString)", isDirectory: true)
        let first = home.appendingPathComponent("Library/Application Support/Cursor/Cache", isDirectory: true)
        let second = home.appendingPathComponent("Library/Application Support/Cursor/CachedData", isDirectory: true)
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: second, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 8_000).write(to: first.appendingPathComponent("a.bin"))
        try Data(repeating: 2, count: 2_000).write(to: second.appendingPathComponent("b.bin"))
        defer { try? FileManager.default.removeItem(at: home) }

        let firstSize = ScanSupport.directorySize(of: first).size
        let secondSize = ScanSupport.directorySize(of: second).size
        let item = JunkItem(
            name: "Cursor",
            path: first.path,
            size: firstSize + secondSize,
            category: .aiJunk,
            detail: "\(first.path)\n\(second.path)"
        )
        let receipts = try JunkTrashService.moveToTrash(item, home: home)
        XCTAssertEqual(receipts.count, 2)
        XCTAssertEqual(Set(receipts.map(\.bytes)), Set([firstSize, secondSize]))
        XCTAssertEqual(receipts.reduce(0) { $0 + $1.bytes }, firstSize + secondSize)
        XCTAssertNotEqual(receipts.map(\.bytes), [item.size, item.size])
    }
}
