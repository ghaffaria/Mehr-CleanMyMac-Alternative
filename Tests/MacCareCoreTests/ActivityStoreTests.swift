import Foundation
import MacCareCore
import XCTest

final class ActivityStoreTests: XCTestCase {
    func testRecordsAndReloadsFixtureEvents() {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("ZurvanHome-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }

        let store = ActivityStore(home: home)
        store.record(
            ActivityEvent(
                module: .anahita,
                kind: .cleanup,
                category: .systemJunk,
                title: "Cleanup",
                itemCount: 3,
                bytes: 4_096,
                savedSeconds: 60,
                detail: "Fixture cleanup"
            )
        )

        let loaded = ActivityStore(home: home).load()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.bytes, 4_096)
        XCTAssertEqual(loaded.first?.module, .anahita)
    }

    func testHealthUsesFreeDiskRatio() {
        XCTAssertEqual(MacHealthLevel.from(freeRatio: 0.40), .excellent)
        XCTAssertEqual(MacHealthLevel.from(freeRatio: 0.10), .fair)
        XCTAssertEqual(MacHealthLevel.from(freeRatio: 0.01), .critical)
    }
}
