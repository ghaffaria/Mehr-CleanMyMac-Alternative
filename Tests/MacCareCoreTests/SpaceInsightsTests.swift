import Foundation
import MacCareCore
import XCTest

final class SpaceInsightsTests: XCTestCase {
    func testParseSnapshotsKeepsOnlyTimeMachineLocals() {
        let text = """
        Snapshots for disk /:
        com.apple.TimeMachine.2026-12-25-153045.local
        com.apple.os.update-ABC
        not-a-snapshot
        """
        let snapshots = SpaceInsightsService.parseSnapshots(text)
        XCTAssertEqual(snapshots.map(\.dateToken), ["2026-12-25-153045"])
    }

    func testFixtureSnapshotDeleteIsBlocked() {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("KhorshidHome-\(UUID().uuidString)", isDirectory: true)
        let snapshot = LocalSnapshot(
            name: "com.apple.TimeMachine.2026-12-25-153045.local",
            dateToken: "2026-12-25-153045"
        )
        XCTAssertThrowsError(
            try SpaceInsightsService.deleteLocalSnapshot(snapshot, home: home, systemHome: false)
        )
    }

    func testAppleSpaceReadsFixtureFoldersOnly() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("KhorshidApple-\(UUID().uuidString)", isDirectory: true)
        let savers = home.appendingPathComponent("Library/Screen Savers", isDirectory: true)
        try FileManager.default.createDirectory(at: savers, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 4_000).write(to: savers.appendingPathComponent("Demo.saver"))
        defer { try? FileManager.default.removeItem(at: home) }

        let items = SpaceInsightsService.appleSpace(home: home, systemHome: false)
        XCTAssertTrue(items.contains { $0.kind == .screenSavers && $0.size >= 4_000 })
        XCTAssertFalse(items.contains { $0.path.hasPrefix("/Library/") || $0.path.hasPrefix("/System/") })
    }

    func testScanCountsHardLinksOnce() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("KhorshidScan-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let original = root.appendingPathComponent("original.bin")
        let linked = root.appendingPathComponent("linked.bin")
        try Data(repeating: 5, count: 600_000).write(to: original)
        try FileManager.default.linkItem(at: original, to: linked)
        defer { try? FileManager.default.removeItem(at: root) }

        let result = try await DiskScanner(options: ScanOptions(minimumIndividualFileSize: 1)).scan(
            roots: [root],
            displayName: "Fixture",
            displayPath: root.path
        )

        XCTAssertGreaterThan(result.apparentSize, result.size)
        XCTAssertEqual(result.children.filter { $0.size == 0 }.count, 1)
        XCTAssertEqual(result.size, result.children.map(\.size).reduce(0, +))
    }
}
