import Foundation
import MacCareCore
import XCTest

final class ReceiptStoreTests: XCTestCase {
    func testReceiptSeparatesTrashFromPermanentRemoval() {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("ZurvanReceipt-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }

        let trash = home.appendingPathComponent(".Trash", isDirectory: true)
        try? FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        try? Data("cache".utf8).write(to: trash.appendingPathComponent("cache"))
        let store = ReceiptStore(home: home)
        store.record(
            CleanupReceipt(
                module: .anahita,
                title: "Cleanup receipt",
                items: [
                    .trashed(name: "cache", originalPath: home.appendingPathComponent("cache").path, trashURL: trash.appendingPathComponent("cache"), bytes: 12),
                    .permanent(name: "old-trash", originalPath: home.appendingPathComponent(".Trash/old").path, bytes: 8)
                ]
            )
        )

        let loaded = ReceiptStore(home: home).load()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.trashedCount, 1)
        XCTAssertEqual(loaded.first?.permanentCount, 1)
        XCTAssertEqual(loaded.first?.items.first?.canPutBack, true)
        XCTAssertEqual(loaded.first?.items.last?.canPutBack, false)
    }

    func testMissingTrashItemLosesPutBack() {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("ZurvanMissing-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let store = ReceiptStore(home: home)
        store.record(
            CleanupReceipt(
                module: .zamyad,
                title: "Clutter receipt",
                items: [
                    .trashed(
                        name: "gone.zip",
                        originalPath: home.appendingPathComponent("gone.zip").path,
                        trashURL: home.appendingPathComponent(".Trash/gone.zip"),
                        bytes: 10
                    )
                ]
            )
        )
        store.markMissingTrashItems()
        let item = ReceiptStore(home: home).load().first?.items.first
        XCTAssertEqual(item?.disposition, .missingFromTrash)
        XCTAssertEqual(item?.canPutBack, false)
    }

    func testPutBackRestoresFixtureItemAndRefusesOverwrite() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("ZurvanPutBack-\(UUID().uuidString)", isDirectory: true)
        let trash = home.appendingPathComponent(".Trash", isDirectory: true)
        let original = home.appendingPathComponent("Library/Caches/demo.bin")
        try FileManager.default.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        try Data("demo".utf8).write(to: original)
        defer { try? FileManager.default.removeItem(at: home) }

        let trashURL = try XCTUnwrap(TrashMover.move(original))
        XCTAssertFalse(FileManager.default.fileExists(atPath: original.path))
        XCTAssertTrue(PutBackService.isTrashPath(trashURL.path))

        let item = ReceiptItem.trashed(name: "demo.bin", originalPath: original.path, trashURL: trashURL, bytes: 4)
        try PutBackService.restore(item)
        XCTAssertTrue(FileManager.default.fileExists(atPath: original.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: trashURL.path))

        let again = try XCTUnwrap(TrashMover.move(original))
        try Data("other".utf8).write(to: original)
        let blocked = ReceiptItem.trashed(name: "demo.bin", originalPath: original.path, trashURL: again, bytes: 4)
        XCTAssertThrowsError(try PutBackService.restore(blocked))
        XCTAssertEqual(try String(contentsOf: original, encoding: .utf8), "other")
        if FileManager.default.fileExists(atPath: again.path) {
            try FileManager.default.removeItem(at: again)
        }
    }
}
